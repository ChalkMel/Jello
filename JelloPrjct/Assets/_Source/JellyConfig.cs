using UnityEngine;
using UnityEngine.Serialization;

[CreateAssetMenu(menuName = "Jelly/Jelly Config")]
public class JellyConfig : ScriptableObject
{
    [field:SerializeField] public float Radius { get; private set; }
    [field:SerializeField] public int ParticleCount { get; private set; }

    [field:SerializeField] public float Spring { get; private set; }
    [field:SerializeField] public float Damper { get; private set; }
    [field:SerializeField] public float NeighborSpring { get; private set; }
    [field:SerializeField] public int   NeighborConnections { get; private set; }

    [field:SerializeField] public float ParticleMass { get; private set; }
    [field:SerializeField] public float ParticleRadius { get; private set; }
    [field:SerializeField] public float DeformationRadius { get; private set; }
}