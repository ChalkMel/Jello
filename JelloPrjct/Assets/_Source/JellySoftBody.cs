using UnityEngine;
using System.Collections.Generic;

[RequireComponent(typeof(MeshFilter), typeof(Rigidbody))]
public class JellySoftBody : MonoBehaviour
{
    [Header("Config")]
    [SerializeField] private JellyConfig config;
    [SerializeField] private GameObject  particlePrefab;

    private Rigidbody _core;
    private Mesh _mesh;
    private Vector3[] _originalVertices, _vertices;
    private readonly List<Rigidbody> _particles = new();
    private readonly List<Vector3> _restLocal = new();
    private float[,] _weights;

    void Start()
    {
        _core = GetComponent<Rigidbody>();
        _core.mass = 1f;
        _core.interpolation = RigidbodyInterpolation.Interpolate;

        _mesh = Instantiate(GetComponent<MeshFilter>().sharedMesh);
        GetComponent<MeshFilter>().mesh = _mesh;
        _originalVertices = _mesh.vertices;
        _vertices = (Vector3[])_originalVertices.Clone();

        BuildParticles();
        BuildSprings();
        BuildWeights();
    }

    void BuildParticles()
    {
        int n = config.ParticleCount;
        float golden = Mathf.PI * (3f - Mathf.Sqrt(5f));
        float r = config.Radius * 0.85f;

        for (int i = 0; i < n; i++)
        {
            float y = 1f - (float)i / (n - 1) * 2f;
            float ring = Mathf.Sqrt(Mathf.Max(0f, 1f - y * y));
            float a = golden * i;
            var local = new Vector3(Mathf.Cos(a) * ring, y, Mathf.Sin(a) * ring) * r;

            var go  = Instantiate(particlePrefab, transform.TransformPoint(local), Quaternion.identity);
            var rb  = go.GetComponent<Rigidbody>();
            var col = go.GetComponent<SphereCollider>();
            rb.mass = config.ParticleMass;
            col.radius = config.ParticleRadius;

            _particles.Add(rb);
            _restLocal.Add(local);
        }
        
        for (int i = 0; i < _particles.Count; i++)
            for (int j = i + 1; j < _particles.Count; j++)
                Physics.IgnoreCollision(
                    _particles[i].GetComponent<Collider>(),
                    _particles[j].GetComponent<Collider>());
    }

    void BuildSprings()
    {
        for (int i = 0; i < _particles.Count; i++)
            AddSpring(_particles[i], _core, config.Radius * 0.85f, config.Spring, config.Damper);

        for (int i = 0; i < _particles.Count; i++)
        {
            var nearest = new List<int>();
            for (int j = 0; j < _particles.Count; j++)
                if (i != j) nearest.Add(j);

            nearest.Sort((a, b) =>
                (_restLocal[i] - _restLocal[a]).sqrMagnitude
                .CompareTo((_restLocal[i] - _restLocal[b]).sqrMagnitude));

            for (int k = 0; k < Mathf.Min(config.NeighborConnections, nearest.Count); k++)
            {
                int j = nearest[k];
                if (j <= i) continue;
                AddSpring(_particles[i], _particles[j],
                    Vector3.Distance(_restLocal[i], _restLocal[j]),
                    config.NeighborSpring, config.Damper);
            }
        }
    }

    void AddSpring(Rigidbody a, Rigidbody b, float d, float spring, float damper)
    {
        var j = a.gameObject.AddComponent<SpringJoint>();
        j.connectedBody = b;
        j.autoConfigureConnectedAnchor = false;
        j.anchor = Vector3.zero;
        j.connectedAnchor = b == _core
            ? b.transform.InverseTransformPoint(a.transform.position)
            : Vector3.zero;
        j.minDistance = j.maxDistance = d;
        j.spring = spring;
        j.damper = damper;
        j.enableCollision = false;
    }

    void BuildWeights()
    {
        _weights = new float[_originalVertices.Length, _particles.Count];
        float inv2 = 1f / (2f * config.DeformationRadius * config.DeformationRadius);
        for (int i = 0; i < _originalVertices.Length; i++)
            for (int j = 0; j < _particles.Count; j++)
                _weights[i, j] = Mathf.Exp(-(_originalVertices[i] - _restLocal[j]).sqrMagnitude * inv2);
    }

    void LateUpdate()
    {
        for (int i = 0; i < _vertices.Length; i++)
        {
            Vector3 disp = Vector3.zero; float sum = 0f;
            for (int j = 0; j < _particles.Count; j++)
            {
                Vector3 delta = transform.InverseTransformPoint(_particles[j].position) - _restLocal[j];
                float w = _weights[i, j];
                disp += delta * w; sum += w;
            }
            if (sum > 0.0001f) disp /= sum;
            _vertices[i] = _originalVertices[i] + disp;
        }
        _mesh.vertices = _vertices;
        _mesh.RecalculateNormals();
        _mesh.RecalculateBounds();
    }

    void OnDestroy()
    {
        foreach (var p in _particles) 
            if (p != null) 
                Destroy(p.gameObject);
        if (_mesh != null) 
            Destroy(_mesh);
    }
}