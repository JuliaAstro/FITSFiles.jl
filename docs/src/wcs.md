# World-coordinate systems

An array of a FITS file can have a description of the world coordinates of its pixels, which is
the keywords of Sect. 8 of the FITS Standard 4.0 and of the papers of the world-coordinate
systems (WCS) that it incorporates. [`WCSKeywords`](@ref) reads the keywords of one version of
the description from a header, with the default values of the standard, and checks them.
[`wcsversions`](@ref) says which versions a header has, where the primary description has a blank
version code and an alternative description has a letter from `A` to `Z` (Sect. 8.2.1).

```julia
julia> hdu = fits("image.fits")[1];

julia> wcsversions(hdu)
2-element Vector{Char}:
 ' '
 'A'

julia> wcs = WCSKeywords(hdu);   # the primary description

julia> wcs.ctype, wcs.crpix
(["RA---TAN", "DEC--TAN"], [256.0, 257.0])

julia> linearmatrix(wcs)         # the matrix of the pixel to the intermediate world coordinates
2×2 Matrix{Float64}:
 -0.003  -0.0
  0.0     0.003

julia> WCSKeywords(hdu, 'A').ctype
2-element Vector{String}:
 "GLON-CAR"
 "GLAT-CAR"
```

The header is always read: a value that is not of its type is a warning, and the keyword has its
default value, and a value that does not satisfy the standard is a warning, and is read as it is.
The same checks are made when an HDU is written, where a problem is an error, unless the keyword
`check` of `write` is `false`.

## The transformation

[`wcs`](@ref) makes the transformation of the pixel coordinates of an array to its world coordinates
from the keywords of a version, with [WorldCoordinates](https://github.com/barrettp/WorldCoordinates.jl),
which has no knowledge of FITS, and the inverse transformation (`inverse`). The pixel coordinates are the
FITS pixel coordinates, so the first pixel of an axis is 1.0, as the first index of an array is. The
transformation does not change the data array: it gives the world coordinates of a position, e.g.,
of a pixel.

```julia
julia> w = wcs(hdu);              # a WCS, or nothing if the header has no such version

julia> w([1.0, 2.0])              # the pixel coordinates to the world coordinates
2-element Vector{Float64}:
 47.50326377236703
 62.79511082956175

julia> inverse(w)(w([1.0, 2.0]))  # and back
2-element Vector{Float64}:
 1.0000000000034
 2.0000000000045

julia> wcs(hdu, 'A');             # the alternative description A
```

The linear transformation of the pixel to the intermediate world coordinates is made from CRPIX,
CDELT, and the PC or CD matrix, or the CROTA of an old header, the world coordinates of a linear axis
are the intermediate coordinates and CRVAL, and a celestial pair of axes, e.g., `RA---TAN` and
`DEC--TAN`, is the projection of the algorithm code of CTYPE (Table 23 of the standard), which has
the parameters PVi_m, and the rotation of the native coordinates to the celestial coordinates, whose
parameters are CRVAL, LONPOLE, LATPOLE, and PVi_m. The non-linear spectral axes, the other
non-linear algorithms, the conventions of the distortions, e.g., `-SIP`, and the time axes are not
implemented yet, and the axes are linear, with a warning.

```@docs
WCS
wcs
WCSKeywords
wcsversions
linearmatrix
```
