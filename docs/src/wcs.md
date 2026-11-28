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

```@docs
WCSKeywords
wcsversions
linearmatrix
```
