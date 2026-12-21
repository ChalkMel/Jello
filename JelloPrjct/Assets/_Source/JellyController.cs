using UnityEngine;

[RequireComponent(typeof(Renderer))]
public class JellyDeformer : MonoBehaviour
{
    [SerializeField] float kickDecay = 4f;
    [SerializeField] float kickForce = 1f;
    Material _mat;
    Vector3 _impactPointOS;
    float _kick;

    static readonly int ImpactPointID = Shader.PropertyToID("_ImpactPoint");
    static readonly int KickID        = Shader.PropertyToID("_Kick");

    void Awake()
    {
        _mat = GetComponent<Renderer>().material;
    }

    void OnCollisionEnter(Collision col)
    {
        _impactPointOS = transform.InverseTransformPoint(col.contacts[0].point);
        _kick = kickForce;
    }

    void Update()
    {
        _kick = Mathf.MoveTowards(_kick, 0f, kickDecay * Time.deltaTime);
        _mat.SetVector(ImpactPointID, _impactPointOS);
        _mat.SetFloat(KickID, _kick);
    }
}