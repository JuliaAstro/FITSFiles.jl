# World-coordinate systems

An array of a FITS file can have a description of the world coordinates of its pixels, which is
the keywords of Sect. 8 of the FITS Standard 4.0 and of the papers of the world-coordinate
systems (WCS) that it incorporates. A header can have more than one description: the primary
description, and the alternative descriptions, which have a letter from `A` to `Z` (Sect. 8.2.1).
When an HDU is made, e.g., when it is read, a [`WCS`](@ref) is made for each version of the header,
with the default values of the standard, and checked. A `WCS` has the keywords as its fields, so
that it does not need the cards, and the transformation of the pixel coordinates to the world
coordinates, and its inverse. `hdu.wcs` is a `NamedTuple` of them: `hdu.wcs.default` is the
primary description, and `hdu.wcs.A` to `hdu.wcs.Z` are the alternative descriptions. It is empty
if the header has no description, and it does not have `default` if the header has only
alternative descriptions. [`wcsversions`](@ref) says which versions a header has.

```julia
julia> hdu = fits("image.fits")[1];

julia> hdu.wcs
(default = WCS(version ' ', 2 axes: "RA---TAN", "DEC--TAN"), A = WCS(version 'A', 2 axes: "GLON-CAR", "GLAT-CAR"))

julia> w = hdu.wcs.default;

julia> w.ctype, w.crpix
(["RA---TAN", "DEC--TAN"], [256.0, 257.0])

julia> linearmatrix(w)     # the matrix of the pixel to the intermediate world coordinates
2×2 Matrix{Float64}:
 -0.003  -0.0
  0.0     0.003

julia> hdu.wcs.A.ctype
2-element Vector{String}:
 "GLON-CAR"
 "GLAT-CAR"
```

The header is always read: a value that is not of its type is a warning, and the keyword has its
default value, and a value that does not satisfy the standard is a warning, and is read as it is.
A version that cannot be made, e.g., a projection that has no parameter, is a warning, and is not
in `hdu.wcs`. The same checks are made when an HDU is written, where a problem is an error, unless
the keyword `check` of `write` is `false`. The WCSs are made from the cards of the HDU when the HDU
is made, and they are not made again if the cards are changed afterward.

## The transformation

A [`WCS`](@ref) is the transformation of the pixel coordinates of an array to its world coordinates,
made with [WorldCoordinates](https://github.com/JuliaAstro/WorldCoordinates.jl),
which has no knowledge of FITS, and the inverse transformation (`inverse`). The pixel coordinates are the
FITS pixel coordinates, so the first pixel of an axis is 1.0, as the first index of an array is. The
transformation does not change the data array: it gives the world coordinates of a position, e.g.,
of a pixel.

```julia
julia> w = hdu.wcs.default;

julia> w([1.0, 2.0])              # the pixel coordinates to the world coordinates
2-element Vector{Float64}:
 47.50326377236703
 62.79511082956175

julia> inverse(w)(w([1.0, 2.0]))  # and back
2-element Vector{Float64}:
 1.0000000000034
 2.0000000000045

julia> hdu.wcs.A([1.0, 2.0])      # the alternative description A
2-element Vector{Float64}:
 10.0
  0.0
```

## Writing

The cards of a header are the written form of the descriptions of an HDU, as the keywords of
the data are the written form of its format. So a [`WCS`](@ref) can be made without a header, from its
keywords, and given to an HDU with the keyword `wcs`. Its cards (see [`wcscards`](@ref)) are made
when the HDU is written, and they are not in the cards of the HDU.

```julia
julia> w = WCS(ctype = ["RA---TAN", "DEC--TAN"], crpix = [256.0, 257.0],
               cdelt = [-0.003, 0.003], crval = [45.83, 63.57], lonpole = 180.0);

julia> hdu = HDU(Image, data; wcs = w);

julia> hdu.wcs.default === w
true

julia> write("image.fits", [HDU(), hdu]);   # WCSAXES, CTYPE1, CRPIX1, ... are written
```

A version that is given replaces the cards of that version of the header, at the place of the
first of them, and the cards of the other versions stay. A version that an HDU has from its cards
is written with them, as they are, if they describe the same keywords as its `WCS`, so a file that is
read is written as it is. The cards that are made are checked as the cards of a header are, which is an
error unless the keyword `check` of `write` is `false`. The deprecated CROTAi is not written.

The linear transformation of the pixel to the intermediate world coordinates is made from CRPIX,
CDELT, and the PC or CD matrix, or the CROTA of an old header, the world coordinates of a linear axis
are the intermediate coordinates and CRVAL, and a celestial pair of axes, e.g., `RA---TAN` and
`DEC--TAN`, is the projection of the algorithm code of CTYPE (Table 23 of the standard), which has
the parameters PVi_m, and the rotation of the native coordinates to the celestial coordinates, whose
parameters are CRVAL, LONPOLE, LATPOLE, and PVi_m.

## Spectral axes

A spectral axis has a coordinate type of Table 25 of the standard (`FREQ`, `ENER`, `WAVN`, `VRAD`, `WAVE`,
`VOPT`, `ZOPT`, `AWAV`, `VELO`, or `BETA`) and, if it is not linear, an algorithm code of Table 26 (Greisen
et al. 2006). `FREQ-W2F` is a frequency that is regularly sampled in wavelength, and `WAVE-LOG` is a
wavelength that is regularly sampled in its logarithm. The axis is linearly sampled in the variable of
the first letter of the code, `X`, which is converted to the variable of the third letter, `P`, that
the type of the coordinate is linearly related to, and then to the coordinate (Eqs. 42 to 47 of the
paper), with the speed of light and the rest frequency or wavelength, `RESTFRQ` or `RESTWAV`, which the
conversions of velocities need. The reference value `CRVAL`, the increment `CDELT` (or the matrix), and the
world coordinates are in the units of `CUNIT`, whose prefixes and alternative units are converted, e.g.,
`MHz`, `Angstrom`, `km/s`, and `eV`, and the dimensionless types, `ZOPT` and `BETA`, are not scaled.

```julia
julia> w = hdu.wcs.default;   # CTYPE1 = 'FREQ-W2F', CUNIT1 = 'MHz', CRVAL1 = 1400.0, CDELT1 = 10.0

julia> w([3.0])               # the frequency of pixel 3, in MHz
1-element Vector{Float64}:
 1420.2898550724638
```

The detector algorithms `-GRI`, for a grating, prism, or grism that is operated in vacuum, and `-GRA`, for one that is operated in dry air, are valid for any
coordinate type of Table 25 (Sect. 5 of the paper). The parameters of the disperser are the keywords `PVi_m` of the spectral axis `i` (Table 6 of the paper): the grating density
`PVi_0` (m⁻¹), the order `PVi_1`, the angle of incidence `PVi_2` (degrees), the index of refraction `PVi_3` (default 1) and its derivative `PVi_4` (m⁻¹), the angle of
the normal to the dispersion plane `PVi_5` (degrees), and the angle of the detector `PVi_6` (degrees). The coordinate is converted from the wavelength of the grism equation
as above, and a disperser that has no dispersion is a warning, and the axis is linear.

```julia
julia> w = hdu.wcs.default;   # CTYPE1 = 'AWAV-GRA', CUNIT1 = 'Angstrom', CRVAL1 = 5225.2, CRPIX1 = 1801.7,
                              # CDELT1 = -0.4334, PV1_0 = 3.16e5, PV1_1 = 1, PV1_2 = 13.9 (Fig. 3 of the paper)

julia> w([1.0])               # the first pixel, which is not 5225.2 + 0.4334 * 1800.7 = 6005.7 of the linear axis
1-element Vector{Float64}:
 6006.11140235981
```

A code or a coordinate type that is not valid for the other, e.g., `FREQ-F2W`, whose coordinate is
related to frequency and not to wavelength, an axis that needs a rest frequency or wavelength that the
header does not have, and a unit that is not one of the type, are warnings, and the axis is linear. The
table lookup (`-TAB`), the conventions of the distortions,
e.g., `-SIP`, the conversions of the spectral reference frames (`SPECSYS`), and the time axes are not
implemented yet, and the axes are linear, with a warning.

```@docs
WCS
wcscards
wcsversions
linearmatrix
```
