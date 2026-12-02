# MaterialX microfacet BSDFs ignore Fresnel (3Delight 2.9.220)

**Version:** 3Delight 2.9.220 darwin-arm64 (Nov 24 2026, 21e665),
free 12-core licence, macOS (Apple silicon). Rendered through HydraNSI
(commit 26722ebe) with OpenUSD 26.08; MaterialX networks declare
`config:mtlx:version = "1.39"`.

## Summary

`ND_dielectric_bsdf` and `ND_generalized_schlick_bsdf` reflect at full
strength whatever their Fresnel inputs. `ior` (dielectric) and
`color0` / `color90` (generalized Schlick) have no effect on the
result; only `weight`, `tint` and `roughness` change it. A dielectric
with IOR 1.5 should reflect about 4% at normal incidence, but it
reflects about 100%. The same happens with the 1.38 libraries.

Since `ND_open_pbr_surface_surfaceshader` and
`ND_standard_surface_surfaceshader` build their specular layer from
`dielectric_bsdf`, every non-metal surface gets a white specular sheen
as bright as its lighting. `specular_ior` and `specular_weight` don't
reduce it.

## Minimal repro

A 2 x 2 plane facing a perspective camera 4 units away, lit by one
`DistantLight` (intensity 0.2, angle 0.53, `normalize = 1`) tilted 15
degrees from the view direction, so the highlight is in the middle of
the plane. The plane's material:

```usda
def Material "M" (prepend apiSchemas = ["MaterialXConfigAPI"])
{
    string config:mtlx:version = "1.39"
    token outputs:mtlx:surface.connect = </M/Surface.outputs:out>
    def Shader "Surface"
    {
        uniform token info:id = "ND_surface"
        token inputs:bsdf.connect = </M/Bsdf.outputs:out>
        token outputs:out
    }
    def Shader "Bsdf"
    {
        uniform token info:id = "ND_dielectric_bsdf"
        float inputs:ior = 1.5
        float2 inputs:roughness = (0.16, 0.16)
        token outputs:out
    }
}
```

Read the linear colour of the middle of the plane.

## Expected vs actual

Middle of the plane, linear values. With a Fresnel factor of about
0.04 at this angle, a dielectric of IOR 1.5 should give about 4% of what
a fully reflecting lobe gives.

| Case (distant light)                                 | Expected | 3Delight 2.9.220 |
|------------------------------------------------------|----------|------------------|
| `dielectric_bsdf`, ior 1.5                           | ~0.01    | 0.237            |
| `dielectric_bsdf`, ior 1.5, `scatter_mode` "R"       | ~0.01    | 0.237            |
| `dielectric_bsdf`, ior 1.5, weight 0.1               | ~0.001   | 0.024            |
| `dielectric_bsdf`, ior 1.5, tint 0.1                 | ~0.001   | 0.024            |
| `generalized_schlick_bsdf`, color0 0.04              | ~0.01    | 0.237            |
| `generalized_schlick_bsdf`, color0 = color90 = 0     | 0.0      | 0.237            |
| OpenPBR, base_color 0, specular_weight 0             | 0.0      | 0.237            |
| the same, specular_ior 1.0 or 3.0                    | 0.0      | 0.237            |

Under a uniform white environment of radiance 1.0 instead, a black
OpenPBR plane (specular_ior 1.5, specular_roughness 0.4) gives 0.039 in
Cycles (its Fresnel share) and 1.00 in 3Delight: the whole environment,
reflected without loss.

Under a distant light (0.53 degrees, normalised), changing
`roughness` changes the highlight's shape (0.1 / 0.4 / 1.0 roughness
gives 0.006 / 0.237 / 0.051 at the plane's middle). The lobe is
evaluated, but its Fresnel factor is always 1.

## Notes

- The OpenPBR shader in `materialx-1.39.zip` passes the modulated
  `eta` to the `dielectric_bsdf` closure as expected. The fault seems
  to be in how the renderer evaluates the closure's Fresnel, not in the
  generated network.
- Diffuse (`base_color`) and light intensities match a reference path
  tracer (Cycles) once the extra specular is subtracted.

## Not a light-sampling artefact

- The extra reflection is the same with no environment at all (one
  distant light): it isn't the dome light counted twice.
- Under a uniform white environment of radiance 1.0 (64x64, 32
  shading samples), OpenPBR planes give:

| Plane                          | Cycles (expected) | 3Delight | 3Delight, `nsi:global:simplelighting` on |
|--------------------------------|-------------------|----------|------------------------------------------|
| black dielectric, IOR 1.5      | 0.039             | 1.00     | 0.00                                     |
| grey 0.5 dielectric, IOR 1.5   | ~0.52             | 1.50     | 0.50                                     |
| metal, base_color 0.9          | ~0.9              | 1.00     | 0.00                                     |

  Simple Lighting removes the specular lobe altogether (metal renders
  black), so it hides the problem rather than fixing it.
