Shader "Custom/Jelly"
{
    Properties
    {
        _Color ("Color", Color) = (1,1,1,1)
        _MainTex ("Texture", 2D) = "white" {}

        [Header(Jelly)]
        _Amplitude ("Amplitude", Float) = 0.15
        _Frequency ("Temporal Frequency", Float) = 8.0
        _WaveSpeed ("Spatial Frequency", Float) = 3.0
        _Falloff ("Falloff", Float) = 1.5
        _Radius ("Impact Radius", Float) = 2.0
        _RadialBoost ("Radial Bulge", Range(0,2)) = 1.0
        _NormalBreath ("Normal Breathing", Range(0,1)) = 0.25

        [Header(Surface)]
        _Smoothness ("Smoothness", Range(0,1)) = 0.7
        _SpecularStrength ("Specular Strength", Range(0,2)) = 0.5
        _FresnelStrength ("Fresnel Strength", Range(0,2)) = 0.4

        [HideInInspector] _ImpactPoint ("Impact Point (Object Space)", Vector) = (0,0,0,0)
        [HideInInspector] _Kick ("Kick Strength", Float) = 0
    }

    SubShader
    {
        Tags { "RenderType"="Opaque" "RenderPipeline"="UniversalPipeline" "Queue"="Geometry" }

        HLSLINCLUDE
        #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"

        CBUFFER_START(UnityPerMaterial)
            float4 _MainTex_ST;
            float4 _Color;
            float _Amplitude;
            float _Frequency;
            float _WaveSpeed;
            float _Falloff;
            float _Radius;
            float4 _ImpactPoint;
            float _Kick;
            float _RadialBoost;
            float _NormalBreath;
            float _Smoothness;
            float _SpecularStrength;
            float _FresnelStrength;
        CBUFFER_END

        TEXTURE2D(_MainTex);
        SAMPLER(sampler_MainTex);
        
        float3 ApplyJelly(float3 posOS, float3 normOS)
        {
            float3 delta = posOS - _ImpactPoint.xyz;
            float  dist  = length(delta);
            
            float3 radialDir = dist > 1e-5 ? delta / dist : float3(0, 0, 0);

            float spatialFalloff = exp(-dist * _Falloff);
            float radiusMask     = saturate((_Radius - dist) / max(_Radius, 1e-4));
            
            float phase = _Time.y * _Frequency - dist * _WaveSpeed;
            float wave  = sin(phase);
            float shock = cos(phase);

            float3 disp = radialDir * shock * _Amplitude * _RadialBoost
                        + normOS   * wave  * _Amplitude * _NormalBreath;

            return posOS + disp * spatialFalloff * _Kick * radiusMask;
        }
        ENDHLSL
        
        Pass
        {
            Name "ForwardLit"
            Tags { "LightMode"="UniversalForward" }

            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag

            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE _MAIN_LIGHT_SHADOWS_SCREEN
            #pragma multi_compile_fragment _ _SHADOWS_SOFT
            #pragma multi_compile _ _ADDITIONAL_LIGHTS_VERTEX _ADDITIONAL_LIGHTS
            #pragma multi_compile_fragment _ _ADDITIONAL_LIGHT_SHADOWS
            #pragma multi_compile_fog

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

            struct Attributes
            {
                float4 positionOS : POSITION;
                float3 normalOS : NORMAL;
                float2 uv : TEXCOORD0;
            };

            struct Varyings
            {
                float4 positionHCS : SV_POSITION;
                float2 uv : TEXCOORD0;
                float3 normalWS : TEXCOORD1;
                float3 positionWS : TEXCOORD2;
                float  fogFactor : TEXCOORD3;
                float4 shadowCoord : TEXCOORD4;
            };

            Varyings vert(Attributes IN)
            {
                Varyings OUT;

                float3 posOS = ApplyJelly(IN.positionOS.xyz, IN.normalOS);
                float3 positionWS = TransformObjectToWorld(posOS);
                float3 normalWS = TransformObjectToWorldNormal(IN.normalOS);

                OUT.positionWS = positionWS;
                OUT.positionHCS = TransformWorldToHClip(positionWS);
                OUT.normalWS = normalWS;
                OUT.uv = TRANSFORM_TEX(IN.uv, _MainTex);
                OUT.fogFactor = ComputeFogFactor(OUT.positionHCS.z);
                OUT.shadowCoord = TransformWorldToShadowCoord(positionWS);

                return OUT;
            }

            half4 frag(Varyings IN) : SV_Target
            {
                half4 tex = SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, IN.uv) * _Color;
                
                float3 dpdx = ddx(IN.positionWS);
                float3 dpdy = ddy(IN.positionWS);
                float3 N = normalize(cross(dpdy, dpdx));
                if (dot(N, normalize(IN.normalWS)) < 0) N = -N;

                float3 V = normalize(GetWorldSpaceViewDir(IN.positionWS));

                Light mainLight = GetMainLight(IN.shadowCoord);
                float atten = mainLight.distanceAttenuation * mainLight.shadowAttenuation;
                
                float ndotl = saturate(dot(N, mainLight.direction));
                float3 diffuse = mainLight.color * ndotl * atten;

                float3 H = normalize(mainLight.direction + V);
                float specPow = exp2(10.0 * _Smoothness + 1.0);
                float spec = pow(saturate(dot(N, H)), specPow) * _SpecularStrength * atten;
                float3 specular = mainLight.color * spec;

               
                float3 ambient = SampleSH(N);
                
                float fresnel = pow(1.0 - saturate(dot(N, V)), 3.0) * _FresnelStrength;
                float3 rim = mainLight.color * fresnel * atten;

                float3 col = tex.rgb * (ambient + diffuse) + specular + rim;
                col = MixFog(col, IN.fogFactor);

                return half4(col, tex.a);
            }
            ENDHLSL
        }
        Pass
        {
            Name "ShadowCaster"
            Tags { "LightMode"="ShadowCaster" }

            ZWrite On
            ZTest LEqual
            ColorMask 0
            Cull Back

            HLSLPROGRAM
            #pragma vertex ShadowVert
            #pragma fragment ShadowFrag
            #pragma multi_compile_vertex _ _CASTING_PUNCTUAL_LIGHT_SHADOW

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Shadows.hlsl"

            float3 _LightDirection;
            float3 _LightPosition;

            struct Attributes
            {
                float4 positionOS : POSITION;
                float3 normalOS   : NORMAL;
            };

            struct Varyings
            {
                float4 positionHCS : SV_POSITION;
            };

            Varyings ShadowVert(Attributes IN)
            {
                Varyings OUT;

                float3 posOS = ApplyJelly(IN.positionOS.xyz, IN.normalOS);
                float3 positionWS = TransformObjectToWorld(posOS);
                float3 normalWS = TransformObjectToWorldNormal(IN.normalOS);

                #if _CASTING_PUNCTUAL_LIGHT_SHADOW
                    float3 lightDirWS = normalize(_LightPosition - positionWS);
                #else
                    float3 lightDirWS = _LightDirection;
                #endif

                float4 shadowPos = TransformWorldToHClip(
                    ApplyShadowBias(positionWS, normalWS, lightDirWS));

                #if UNITY_REVERSED_Z
                    shadowPos.z = min(shadowPos.z, UNITY_NEAR_CLIP_VALUE);
                #else
                    shadowPos.z = max(shadowPos.z, UNITY_NEAR_CLIP_VALUE);
                #endif

                OUT.positionHCS = shadowPos;
                return OUT;
            }

            half4 ShadowFrag(Varyings IN) : SV_Target { return 0; }
            ENDHLSL
        }
        Pass
        {
            Name "DepthOnly"
            Tags { "LightMode"="DepthOnly" }

            ZWrite On
            ColorMask 0
            Cull Back

            HLSLPROGRAM
            #pragma vertex DepthVert
            #pragma fragment DepthFrag

            struct Attributes
            {
                float4 positionOS : POSITION;
                float3 normalOS   : NORMAL;
            };

            struct Varyings { float4 positionHCS : SV_POSITION; };

            Varyings DepthVert(Attributes IN)
            {
                Varyings OUT;
                float3 posOS = ApplyJelly(IN.positionOS.xyz, IN.normalOS);
                OUT.positionHCS = TransformWorldToHClip(TransformObjectToWorld(posOS));
                return OUT;
            }

            half4 DepthFrag(Varyings IN) : SV_Target { return 0; }
            ENDHLSL
        }
    }
}