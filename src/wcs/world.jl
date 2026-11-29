####    The transformation of the pixel coordinates to the world coordinates of the WCS keywords (Sect. 8 of the standard)

#  The transformation is made by WorldCoordinates, which does not know the keywords of FITS: the keywords of a WCS give the
#  parameters of its transforms, which are composed here. A pixel coordinate is the FITS pixel coordinate, where the first pixel of an axis is 1.0 and the
#  index of the array (Sect. 8.1).

const WC = WorldCoordinates

#  The coordinate types of the longitude and latitude axes of a celestial system, which are the first 4 characters of CTYPEia (Sect. 8.3): RA-- and DEC-,
#  xLON and xLAT, and yzLN and yzLT
const WCSLONGITUDE = r"^(RA--|[A-Z]LON|[A-Z]{2}LN)$"
const WCSLATITUDE = r"^(DEC-|[A-Z]LAT|[A-Z]{2}LT)$"

"""
    WCS(hdu::HDU, version = ' '; tables = nothing)
    WCS(cards, version = ' '; tables = nothing)

The world-coordinate system (WCS) of an HDU, or of a vector of cards, which has the keywords of one version of the description with the default values of the
standard (Sect. 8), and the transformation of the pixel coordinates of an array to its world coordinates, and its inverse. It does not need the cards after it is
made. The `version` is the version code of the description: a blank for the primary description, and a letter from `'A'` to `'Z'` for an alternative
description (Sect. 8.2.1). [`wcsversions`](@ref) gives the versions that a header has, and `hdu.wcs` has the `WCS` of each of them, which are made when the HDU is made (`hdu.wcs.default` is the primary description, and `hdu.wcs.A` to `hdu.wcs.Z` are the alternative descriptions).

A `WCS` is called with the vector of the pixel coordinates, one for each axis of the WCS, and returns the vector of the world coordinates, e.g.,
`hdu.wcs.default([10.0, 20.0])` for an image with two axes; the first pixel of an axis has the pixel coordinate 1.0, as the first index of an array does.
`inverse(wcs)` is the transformation of the world coordinates to the pixel coordinates.

A header is always read: a value that is not of its type, e.g., a CRPIX that is a string, is a warning, and the keyword has its default value, and a
value that does not satisfy the standard, e.g., a CDELT of 0, is a warning, and is read as it is. A WCS that is written is checked in the same way
(`check = false` to `write` writes it as it is).

The transformation is the linear transformation of the pixel coordinates to the intermediate world coordinates (CRPIX, CDELT, and the PC or CD matrix, or
CROTA of old headers, Eqs. 9 to 11), and then the world coordinates, which are the intermediate world coordinates and the reference value (CRVAL) of
a linear axis, and the celestial coordinates (α, δ) of the pair of axes of a celestial system, which are the projection of the intermediate world
coordinates by the algorithm code of CTYPEia, e.g., `RA---TAN` and `DEC--TAN`, and the rotation of the native coordinates, whose parameters are CRVAL, LONPOLE, LATPOLE, and PVi_m
(Sect. 8.3). The projections are those of Table 23 of the standard; a pair of axes whose types have no algorithm code is linear. A spectral axis (Sect. 8.4, Table 25) that
has an algorithm code of Table 26 is the chain of Greisen et al. (2006, Sect. 3.4.2): the axis is linearly sampled in the variable of the first letter of the code, and
the coordinate is converted from it, with the rest frequency or wavelength (RESTFRQ or RESTWAV), where CRVAL, CDELT, and the matrix are in the units of CUNIT, and the
logarithmic axis, `-LOG`, is S_r exp(w/S_r). The axis of a grating, prism, or grism, `-GRI` for the vacuum wavelength and `-GRA` for the air wavelength, has the grism
parameters PVi_m (Sect. 5 of Paper III, Table 6). The coordinate of an axis of the table lookup, `-TAB` (Sect. 6 of Paper III), is looked up in the coordinate array of a binary
table of another HDU of the file: PSi_0 is the EXTNAME of the table, PVi_1 and PVi_2 are its EXTVER and EXTLEVEL (default 1), PSi_1 is the column of the coordinate array,
PSi_2 is the column of its indexing vector (default none), and PVi_3 is the axis of the array of the axis `i` (default 1). The HDUs of a file that is read with [`fits`](@ref)
have it, and the other HDUs of a file are the keyword `tables`, which is an HDU or a collection of HDUs, so a `-TAB` axis that has no table is a warning that the WCS is
not used. The celestial axes have the distortions of the SIP convention, which is the suffix `-SIP` of the coordinate types of both axes, e.g., `RA---TAN-SIP`,
and corrects the pixel coordinates with the polynomials A_p_q and B_p_q before the linear transformation, and of the TPV convention, which is the algorithm code `TPV` in place of `TAN`,
and corrects the intermediate world coordinates with the polynomials of the parameters PVi_m after it. The distortion functions of Paper IV (Calabretta et al.), `CPDISja` for a correction of the pixel coordinates before the matrix and `CQDISia` for one of the
intermediate pixel coordinates after it, are the polynomial (`Polynomial`, with the record-valued keywords `DPja` and `DQia`) and the lookup in the array of an image extension
of the EXTNAME `WCSDVARR` (`Lookup`), which is made like the table of `-TAB`, from the HDUs of the file. An axis that has another non-linear algorithm or convention is not
implemented yet, and is read as a linear axis, with a warning.

The fields are the keywords:

- `version`, `name` (WCSNAMEa, default `""`), and `naxes`, the number of axes of the WCS (WCSAXESa, default NAXIS or the largest index of the
  keywords, which is more than the number of axes of the array when the WCS has more)
- `ctype`, `cunit`, and `cname`, the strings of each axis (`""` if there is none), `crpix`, the reference pixel of each pixel axis (default 0.0), `crval`,
  the world coordinate of the reference point of each axis (default 0.0), `cdelt`, the increment of each axis (default 1.0), `crder` and `csyer`, the
  random and systematic errors of each axis (default 0.0), and `crota`, the rotation of each axis (default 0.0), which is deprecated and is read for the
  primary description only
- `pc`, the linear-transformation matrix of the pixel axes to the intermediate-coordinate axes (default the identity), and `cd`, the matrix that has the
  scale, which is `nothing` if the header does not have a CDi_ja keyword, and has zeros for the elements that it does not have if it does; the
  header is in the CDi_ja form if there is one and in the PCi_ja form otherwise (see [`linearmatrix`](@ref))
- `pv` and `ps`, the numeric and string parameters of the axes, whose keys are the tuples of the axis and the number of the parameter
- `distortions`, the distortions of Paper IV, whose keys are the tuples of `:prior` or `:sequent` and the axis, and whose values are the `NamedTuple` of the `code` (CPDISja
  or CQDISia), the largest correction, `error` (CPERRja or CQERRia, or `nothing`), and the `parameters` of its record-valued keywords (DPja or DQia), which is the dictionary of the
  field-specifier, e.g., `"TERM.1.COEFF"`, and its value; and `dverr`, the largest error of all of them in pixels (DVERRa, or `nothing`)
- `time`, the global time keywords (Sect. 9), which have no version code, with the keyword as the key and its value: `TIMESYS`, `MJDREF`, `MJDREFI`, `MJDREFF`, `JDREF`,
  `JDREFI`, `JDREFF`, `DATEREF`, `TREFPOS`, `TREFDIR`, `PLEPHEM`, `TIMEUNIT`, `TIMEOFFS`, `TIMSYER`, `TIMRDER`, `TIMEDEL`, `TIMEPIXR`, `DATE-BEG`, `DATE-END`, `MJD-BEG`,
  `MJD-END`, `TSTART`, `TSTOP`, `XPOSURE`, `TELAPSE`, `JEPOCH`, `BEPOCH`, `OBSGEO-B`, `OBSGEO-L`, `OBSGEO-H`, and `OBSORBIT`, whose defaults, e.g., the time scale `UTC`, are those of
  the standard and are not stored; the dictionary has only the keywords that the header has (see [`timereference`](@ref), and [`timeaxes`](@ref) for the time axes); and `phase`, the zero
  point (CZPHSia) and the period (CPERIia) of a phase axis, with the keys `(:zero, i)` and `(:period, i)`
- `sip`, the keywords of the SIP convention of a distortion, which have no version code, with the keyword as the key, e.g., `"A_ORDER"` and `"A_2_0"`, and are empty if the
  header does not have them
- `lonpole` and `latpole`, which are `nothing` if the header does not have them, since their default values depend on the projection, `radesys`, which
  is ICRS if the header has neither a RADESYS nor an EQUINOX, and FK4 or FK5 for an EQUINOX before or after 1984, and `equinox`, which is 1950.0 for FK4 and
  FK4-NO-E, and 2000.0 for FK5, if it is not given, and `nothing` for the other systems
- `restfrq` and `restwav`, `specsys`, `ssysobs` (default `"TOPOCENT"`), `ssyssrc`, `velosys`, `zsource`, and `velangl` (default 90.0) of a spectral
  axis (Sect. 8.4), and `obsgeo`, the position of the observation, `mjdobs` and `dateobs`, and `mjdavg` and `dateavg`, which are `nothing` if they
  are not given, except for `mjdobs`, which is that of `dateobs` if the header has a DATE-OBS only (Sect. 8.3)
- `forward` and `backward`, the transformations of the pixel to the world coordinates, and of the world to the pixel coordinates

A keyword that is deprecated, i.e., CROTAi, EPOCH, RADECSYS, and RESTFREQ, is read for the primary description, with a warning, since a new FITS file
should not have it. A keyword that has an axis whose number is more than WCSAXESa is not used.
"""
struct WCS{F, B}
    version::Char
    name::String
    naxes::Int
    ctype::Vector{String}
    cunit::Vector{String}
    cname::Vector{String}
    crpix::Vector{Float64}
    crval::Vector{Float64}
    cdelt::Vector{Float64}
    crder::Vector{Float64}
    csyer::Vector{Float64}
    crota::Vector{Float64}
    pc::Matrix{Float64}
    cd::Union{Matrix{Float64}, Nothing}
    pv::Dict{Tuple{Int, Int}, Float64}
    ps::Dict{Tuple{Int, Int}, String}
    sip::Dict{String, Float64}
    distortions::Dict{Tuple{Symbol, Int}, WCSDISTORTION}
    lonpole::Union{Float64, Nothing}
    latpole::Union{Float64, Nothing}
    radesys::String
    equinox::Union{Float64, Nothing}
    restfrq::Union{Float64, Nothing}
    restwav::Union{Float64, Nothing}
    specsys::Union{String, Nothing}
    ssysobs::String
    ssyssrc::Union{String, Nothing}
    velosys::Union{Float64, Nothing}
    zsource::Union{Float64, Nothing}
    velangl::Float64
    dverr::Union{Float64, Nothing}
    obsgeo::Union{NTuple{3, Float64}, Nothing}
    mjdobs::Union{Float64, Nothing}
    dateobs::Union{String, Nothing}
    mjdavg::Union{Float64, Nothing}
    dateavg::Union{String, Nothing}
    time::Dict{String, Union{Float64, String}}
    phase::Dict{Tuple{Symbol, Int}, Float64}
    forward::F
    backward::B
end

"""
    linearmatrix(wcs::WCS)

The matrix of the linear transformation of the pixel coordinates `p` to the intermediate world coordinates `x`, which is `x = M (p - r)` for the
reference pixel `r` (`crpix`) (Eqs. 9 to 11 of the standard): the `cd` matrix, which has the scale, if the keywords are in the CDi_ja form, and the product of
`cdelt` and the `pc` matrix, `M[i, j] = cdelt[i] pc[i, j]`, if they are in the PCi_ja form.
"""
linearmatrix(wcs::Union{WCS, NamedTuple}) = isnothing(wcs.cd) ? wcs.cdelt .* wcs.pc : copy(wcs.cd)

(wcs::WCS)(pixel::AbstractVector{<:Real}) = wcs.forward(pixel)

#  The inverse of a `WCS` is the transformation of the world coordinates to the pixel coordinates, and the inverse of that is the `WCS`
WC.inverse(wcs::WCS) = WCS((getfield(wcs, i) for i in 1:fieldcount(WCS) - 2)..., wcs.backward, wcs.forward)

Base.show(io::IO, wcs::WCS) = print(io, "WCS(version ", repr(wcs.version), ", ", wcs.naxes, " axes: ", join(repr.(wcs.ctype), ", "), ")")

#  The coordinate type and the algorithm code of CTYPEia, which has the code in characters 6 to 8 if the fifth is a hyphen (Sect. 8.2), or an empty code
function splitctype(ctype::AbstractString)
    text = rstrip(ctype)
    length(text) >= 6 && text[5] == '-' ? (text[1:4], rstrip(text[6:min(end, 8)])) : (text, "")
end

#  The axes of the celestial system and their algorithm code, which are the longitude and latitude axes with the same algorithm code, or `nothing` (Sect. 8.3). An
#  axis that has only one of them, or different codes, is linear, with a warning.
function celestialaxes(keywords)
    types = splitctype.(keywords.ctype)
    #  (a longitude or a latitude that has the table lookup is the coordinate of the table, and not of a projection)
    longitude = findall(t -> occursin(WCSLONGITUDE, t[1]) && !isempty(t[2]) && t[2] != "TAB", types)
    latitude = findall(t -> occursin(WCSLATITUDE, t[1]) && !isempty(t[2]) && t[2] != "TAB", types)
    isempty(longitude) && isempty(latitude) && return nothing
    if length(longitude) != 1 || length(latitude) != 1 || types[longitude[1]][2] != types[latitude[1]][2]
        @warn "The CTYPEs $(join(repr.(filter(!isempty, keywords.ctype)), ", ")) are not one pair of a longitude axis and a latitude axis with the same algorithm code " *
            "(Sect. 8.3), so they are read as linear axes."
        return nothing
    end
    (longitude[1], latitude[1], types[longitude[1]][2])
end

#  The parameters of a projection, which PVi_m of the latitude axis i has, and their default values (Table 13 of Calabretta & Greisen 2002): a function of the
#  value of the parameter m, and the default value of it, which makes the projection, for each algorithm code of Table 23. A parameter that has no default is an
#  error if it is not there.
const WCSPROJECTIONS = Dict{String, Function}(
    "AZP" => p -> WC.Azimuthal(p(1, 0.0), p(2, 0.0)),
    "SZP" => p -> WC.AzimuthalSlant(p(1, 0.0), p(2, 0.0), p(3, 90.0)),
    "TAN" => p -> WC.Gnomonic(),
    "STG" => p -> WC.Stereographic(),
    "SIN" => p -> WC.SlantOrthographic(p(1, 0.0), p(2, 0.0)),
    "ARC" => p -> WC.ZenithalEquidistant(),
    "ZPN" => p -> WC.ZenithalPolynomial(Tuple(p(m, 0.0) for m = 0:something(findlast(m -> p(m, 0.0) != 0.0, 0:30), 1) - 1)),
    "ZEA" => p -> WC.ZenithalEqualArea(),
    "AIR" => p -> WC.Airy(p(1, 90.0)),
    "CYP" => p -> WC.CylindricalPerspective(p(1, 1.0), p(2, 1.0)),
    "CEA" => p -> WC.CylindricalEqualArea(p(1, 1.0)),
    "CAR" => p -> WC.PlateCarree(),
    "MER" => p -> WC.Mercator(),
    "SFL" => p -> WC.SansonFlamsteed(),
    "PAR" => p -> WC.Parabolic(),
    "MOL" => p -> WC.Mollweide(),
    "AIT" => p -> WC.HammerAitoff(),
    "COP" => p -> WC.ConicPerspective(p(1, nothing), p(2, 0.0)),
    "COE" => p -> WC.ConicEqualArea(p(1, nothing), p(2, 0.0)),
    "COD" => p -> WC.ConicEquidistant(p(1, nothing), p(2, 0.0)),
    "COO" => p -> WC.ConicOrthomorphic(p(1, nothing), p(2, 0.0)),
    "BON" => p -> WC.BonneEqualArea(p(1, nothing)),
    "PCO" => p -> WC.Polyconic(),
    "TSC" => p -> WC.TangentialSphericalCube(),
    "CSC" => p -> WC.COBESphericalCube(),
    "QSC" => p -> WC.QuadrilateralizedSphericalCube(),
    "HPX" => p -> WC.HPX(p(1, 4.0), p(2, 3.0)),
    "XPH" => p -> WC.XPH(),
)

#  The default native latitude of the fiducial point of the algorithm codes of Table 23: 90° for the zenithal projections, and the polar HEALPix projection (WCS
#  Paper V), the latitude θa of the conic projections, and 0° for the others. The native longitude is 0°.
const WCSZENITHAL = ("AZP", "SZP", "TAN", "STG", "SIN", "ARC", "ZPN", "ZEA", "AIR", "XPH")
const WCSCONIC = ("COP", "COE", "COD", "COO")

WCS(hdu::HDU, version::Char = ' '; tables = nothing) = WCS(getfield(hdu, :cards), version; tables)
function WCS(cards::Cards, version::Char = ' '; tables = nothing)
    keywords = wcskeywords(cards, version)
    forward, backward = transforms(keywords, tables)
    WCS(values(keywords)..., forward, backward)
end

#  The transformation of the pixel coordinates to the world coordinates of the keywords, and its inverse
function transforms(keywords, tables = nothing)
    naxes = keywords.naxes
    naxes > 0 || throw(ArgumentError("The WCS of version $(repr(keywords.version)) has no axes."))
    celestial = celestialaxes(keywords)
    #  The convention of the SIP distortion is the suffix of both of the axes of the celestial system
    sipaxes = !isnothing(celestial) && hassip(keywords.ctype[celestial[1]]) && hassip(keywords.ctype[celestial[2]])
    #  The spectral axes that have an algorithm (the ones that cannot be made have been warned about, and are linear)
    spectral = Pair{Int, Any}[]
    #  The axes that have another non-linear algorithm are not implemented yet, and a coordinate type that is longer than 8 characters is a convention of a distortion
    #  (e.g., RA---TAN-SIP), which is not implemented yet either
    for (i, ctype) in enumerate(keywords.ctype)
        #  (the axes of a longitude or a latitude that are not a pair have been warned about)
        celestialaxis = (!isnothing(celestial) && i in celestial[1:2]) || (!isempty(splitctype(ctype)[2]) &&
            (occursin(WCSLONGITUDE, splitctype(ctype)[1]) || occursin(WCSLATITUDE, splitctype(ctype)[1])))
        coordinate, code = splitctype(ctype)
        code == "TAB" && continue
        length(rstrip(ctype)) > 8 && !(sipaxes && i in celestial[1:2]) && @warn "CTYPE$i is $(repr(rstrip(ctype))), which has a convention of a distortion that is not implemented yet, so it is not used."
        if haskey(WCSSPECTRAL, coordinate) && !isempty(code)
            algorithm = spectralaxis(keywords, i, coordinate, code)
            isnothing(algorithm) || push!(spectral, i => algorithm)
            continue
        end
        celestialaxis || isempty(code) || @warn "CTYPE$i is $(repr(rstrip(ctype))), whose algorithm code $code is not implemented yet, so the axis is read as a linear axis."
    end

    #  The linear transformation of the pixel coordinates to the intermediate world coordinates, where the CD form has the scale, and the PC form has CDELT
    matrix, scale = isnothing(keywords.cd) ? (pixelmatrix(keywords, celestial), keywords.cdelt) : (keywords.cd, ones(naxes))
    linear = WC.affine_inv(WC.Affine(keywords.crpix, matrix, scale))
    #  The sequent distortions of Paper IV correct the intermediate pixel coordinates q, which are the matrix and not the scale (Eq. 4 of the paper), and the prior ones correct
    #  the pixel coordinates before the matrix (Eq. 3)
    prior, sequent = paper4distortions(keywords, tables)
    isnothing(sequent) || (linear = WC.affine_inv(WC.Affine(zeros(naxes), Matrix{Float64}(I, naxes, naxes), scale)) ∘ WC.distort(sequent) ∘
        WC.affine_inv(WC.Affine(keywords.crpix, matrix, ones(naxes))))
    #  The distortion of the SIP convention corrects the pixel coordinates before it (both axes of the pair have the suffix), and that of the TPV convention corrects the
    #  intermediate world coordinates after it
    if sipaxes
        linear = linear ∘ WC.distort(sipdistortion(keywords, celestial[1:2]...))
    elseif !isnothing(celestial) && celestial[3] == "TPV"
        linear = WC.distort(tpvdistortion(keywords, celestial[1:2]...)) ∘ linear
    end
    isnothing(prior) || (linear = linear ∘ WC.distort(prior))
    #  The world coordinates of a linear axis are the intermediate world coordinates and the reference value, and those of a celestial axis are the rotation
    offset = copy(keywords.crval)
    isnothing(celestial) || (offset[celestial[1]] = offset[celestial[2]] = 0.0)
    #  (and that of a spectral axis of an algorithm is the chain that has the reference value)
    for (i, _) in spectral
        offset[i] = 0.0
    end
    #  (the reference value is added by an Affine of the opposite shift, the identity, and the unit scale)
    forward = WC.affine_inv(WC.Affine(-offset, Matrix{Float64}(I, naxes, naxes), ones(naxes))) ∘ linear
    if !isnothing(celestial)
        #  (the parameters PVi_m of the TPV convention are the coefficients of the distortion, and the projection is the tangent plane)
        projection = celestial[3] == "TPV" ? celestialtransform(merge(keywords, (; pv = Dict{Tuple{Int, Int}, Float64}())), celestial[1:2]..., "TAN") :
            celestialtransform(keywords, celestial...)
        forward = WC.onaxes(WC.inverse(projection), celestial[1:2], (:x, :y)) ∘ forward
    end
    for (i, algorithm) in spectral
        forward = WC.onaxes(algorithm, (i,), (:x,)) ∘ forward
    end
    #  The axes of the table lookup have the reference value in their indexing values (Eq. 87), which is the offset
    for (axes, algorithm) in tabalgorithms(keywords, tables)
        forward = WC.onaxes(algorithm, axes, tabkeys(:ψ, length(axes))) ∘ forward
    end
    forward, WC.inverse(forward)
end

#  The matrix of the pixel to intermediate world coordinates with the rotation of the old headers, CROTAi of the latitude axis, which the standard translates
#  as Eq. 187 of Calabretta & Greisen (2002), with λ = CDELT2/CDELT1, if the header has no PC or CD keywords
function pixelmatrix(keywords, celestial)
    matrix = copy(keywords.pc)
    longitude, latitude = isnothing(celestial) ? (1, 2) : celestial[1:2]
    latitude <= keywords.naxes && longitude <= keywords.naxes || return matrix
    ρ = keywords.crota[latitude]
    if !iszero(ρ) && matrix == I
        λ = keywords.cdelt[latitude] / keywords.cdelt[longitude]
        matrix[longitude, longitude] = matrix[latitude, latitude] = cosd(ρ)
        matrix[longitude, latitude] = -λ * sind(ρ)
        matrix[latitude, longitude] = sind(ρ) / λ
    end
    matrix
end

#  The native fiducial point of the projection, and the rotation of the native coordinates to the celestial coordinates, and the projection (Sect. 8.3, and
#  Calabretta & Greisen 2002, Sects. 2.2 to 2.5): the native longitude and latitude, PVi_1 and PVi_2 of the longitude axis, have the defaults of Table 23, the
#  native longitude of the celestial pole is LONPOLEa, or PVi_3 of the longitude axis, and has the default of Sect. 8.3, and the native latitude, LATPOLEa, or PVi_4,
#  chooses between two solutions.
function celestialtransform(keywords, longitude::Integer, latitude::Integer, code::AbstractString)
    haskey(WCSPROJECTIONS, code) || throw(ArgumentError("The algorithm code $code of CTYPE$longitude, $(repr(keywords.ctype[longitude])), is not a celestial " *
        "projection of Table 23 of the standard."))
    #  The parameters of the projection are those of the latitude axis
    function parameter(m, default)
        value = get(keywords.pv, (latitude, m), default)
        isnothing(value) && throw(ArgumentError("PV$(latitude)_$m is required by the projection $code, but the header does not have it."))
        value
    end
    projection = WCSPROJECTIONS[code](parameter)
    ϕ0 = get(keywords.pv, (longitude, 1), 0.0)
    θ0 = get(keywords.pv, (longitude, 2),
        code in WCSZENITHAL ? 90.0 : code in WCSCONIC ? Float64(parameter(1, nothing)) : 0.0)
    α0, δ0 = keywords.crval[longitude], keywords.crval[latitude]
    ϕp = something(keywords.lonpole, get(keywords.pv, (longitude, 3), nothing), WC.defaultlonpole(ϕ0, δ0, θ0))
    latpole = something(keywords.latpole, get(keywords.pv, (longitude, 4), nothing), Some(nothing))
    αp, δp = WC.nativepole(ϕ0, θ0, α0, δ0, ϕp; latpole)
    #  The fiducial point is the origin of the plane of the projection, which is the projection of (ϕ0, θ0) if the header gives them (Calabretta & Greisen 2002,
    #  Sect. 2.5), and is the origin for the default fiducial points of Table 23
    plane = WC.project(projection)((ϕ = ϕ0, θ = θ0))
    origin = WC.Affine([-plane.x, -plane.y], [1.0 0.0; 0.0 1.0], [1.0, 1.0])
    WC.affine(origin) ∘ WC.project(projection) ∘ WC.rotate(WC.Spherical(ϕ0, θ0, α0, δ0, ϕp, δp, αp, δp))
end

#  The key of the version of a WCS in `hdu.wcs`: `default` for the primary description, and the letter for an alternative description
wcskey(version::Char) = version == ' ' ? :default : Symbol(version)

#  The WCSs that the keyword `wcs` of an HDU gives, which is a `WCS`, or a `NamedTuple`, a tuple, or a vector of them
function givenwcs(wcs)
    list = isnothing(wcs) ? () : wcs isa WCS ? (wcs,) : wcs isa NamedTuple ? values(wcs) : wcs
    (list isa Union{Tuple, AbstractVector} && all(w -> w isa WCS, list)) || throw(ArgumentError(
        "The keyword wcs is a WCS, or a NamedTuple, a tuple, or a vector of WCSs, but it is $(repr(wcs))."))
    allunique(w.version for w in list) || throw(ArgumentError("The keyword wcs has more than one WCS of the same version."))
    list
end

#  The WCSs of an HDU, which it has when it is made: the WCSs that are given, and those of the other versions of the header, which has been read, and whose problems
#  have been warned about by `verify!`, so the warnings of the keywords are not repeated. A WCS of a header that cannot be made, e.g., a projection that has no
#  parameter, is a warning and is not used, since an HDU is always read.
function makewcs(cards::Cards, given = ())
    made = Pair{Char, WCS}[w.version => w for w in given]
    for version in wcsversions(cards)
        any(w -> w.version == version, given) && continue
        try
            keywords = Logging.with_logger(Logging.NullLogger()) do
                wcskeywords(cards, version)
            end
            #  A WCS of a -TAB axis needs the table of another HDU, so it is made after all of the HDUs of a file are read (see `maketables!`)
            needstables(keywords) && get(task_local_storage(), TABLATER, false) && continue
            forward, backward = transforms(keywords)
            push!(made, version => WCS(values(keywords)..., forward, backward))
        catch e
            e isa InterruptException && rethrow()
            message = e isa ArgumentError ? e.msg : sprint(showerror, e)
            @warn "The WCS of version $(repr(version)) cannot be made: $message$(endswith(message, '.') ? "" : ".") It is not used."
        end
    end
    sort!(made; by = first)
    (; (wcskey(version) => wcs for (version, wcs) in made)...)
end

"""
    WCS(; version = ' ', <keywords>)

A world-coordinate system (WCS) that is made from its keywords, which have the default values of the standard (Sect. 8), instead of from a header. It is given to an HDU
with the keyword `wcs` of [`HDU`](@ref), and its cards are made when the HDU is written (see [`wcscards`](@ref)).

The keywords are the fields of [`WCS`](@ref): `name`, `naxes`, `ctype`, `cunit`, `cname`, `crpix`, `crval`, `cdelt`, `crder`, `csyer`, `pc`, `cd`, `pv`, `ps`, `sip`, `distortions`, `lonpole`,
`latpole`, `radesys`, `equinox`, `restfrq`, `restwav`, `specsys`, `ssysobs`, `ssyssrc`, `velosys`, `zsource`, `velangl`, `dverr`, `obsgeo`, `mjdobs`, `dateobs`, `mjdavg`, and
`dateavg`, and the global time keywords `time`, e.g., `time = ["TIMESYS" => "TT", "MJDREF" => 55197.0]`, and `phase`. The vectors have an element for each axis, and the number of axes, `naxes`, is the length of the longest one, if it is not given. `pv` and `ps` are dictionaries,
or vectors of pairs, whose keys are the tuples of the axis and of the number of the parameter, e.g., `pv = [(2, 1) => 45.0]` for PV2_1, and `sip` is the dictionary, or the vector of
pairs, of the keywords of the SIP convention, e.g., `sip = ["A_ORDER" => 2, "A_2_0" => 3.3e-5, "B_ORDER" => 2]`. The deprecated `crota` is not a keyword. The keyword `tables` is the HDU, or the collection of HDUs, that have the coordinate arrays of the axes of the table lookup (`-TAB`), and the distortion arrays of the lookups of
Paper IV. `distortions` is a dictionary, or a vector of pairs, of the key, `(:prior, j)` or `(:sequent, i)`, and a `NamedTuple` of `code`, and optionally `parameters` and `error`, e.g.,
`distortions = [(:prior, 1) => (code = "Polynomial", parameters = ["NAXES" => 1, "NTERMS" => 1, "TERM.1.COEFF" => 1e-5, "TERM.1.VAR.1" => 2])]`.

```julia
WCS(ctype = ["RA---TAN", "DEC--TAN"], crpix = [256.0, 257.0], cdelt = [-0.003, 0.003], crval = [45.83, 63.57], lonpole = 180.0)
```
"""
function WCS(; version::Char = ' ', naxes = nothing, name = "", ctype = nothing, cunit = nothing, cname = nothing, crpix = nothing, crval = nothing, cdelt = nothing,
    crder = nothing, csyer = nothing, pc = nothing, cd = nothing, pv = Pair{Tuple{Int, Int}, Float64}[], ps = Pair{Tuple{Int, Int}, String}[], sip = Pair{String, Float64}[], distortions = Pair{Tuple{Symbol, Int}, NamedTuple}[],
    lonpole = nothing, latpole = nothing, radesys = nothing, equinox = nothing, restfrq = nothing, restwav = nothing, specsys = nothing, ssysobs = "TOPOCENT",
    ssyssrc = nothing, velosys = nothing, zsource = nothing, velangl = 90.0, dverr = nothing, obsgeo = nothing, mjdobs = nothing, dateobs = nothing, mjdavg = nothing, dateavg = nothing,
    time = Pair{String, Any}[], phase = Pair{Tuple{Symbol, Int}, Float64}[], tables = nothing)
    (version == ' ' || 'A' <= version <= 'Z') || throw(ArgumentError(
        "The version of a WCS is a blank, for the primary description, or a letter from A to Z, but it is $(repr(version)) (Sect. 8.2.1)."))
    vectors = (ctype = ctype, cunit = cunit, cname = cname, crpix = crpix, crval = crval, cdelt = cdelt, crder = crder, csyer = csyer)
    matrices = (pc = pc, cd = cd)
    given = Int[length(v) for v in values(vectors) if !isnothing(v)]
    append!(given, Int[size(m, 1) for m in values(matrices) if !isnothing(m)])
    n = isnothing(naxes) ? maximum(given; init = 0) : Int(naxes)
    n > 0 || throw(ArgumentError("The WCS has no axes: give the number of axes, naxes, or a keyword of the axes."))
    function peraxis(key, value, default, T)
        isnothing(value) && return fill(default, n)
        length(value) == n || throw(ArgumentError("The keyword $key of the WCS has $(length(value)) elements, but it has $n axes."))
        T[value...]
    end
    function matrix(key, value, default)
        isnothing(value) && return default
        size(value) == (n, n) || throw(ArgumentError("The keyword $key of the WCS has the size $(size(value)), but it has $n axes."))
        Matrix{Float64}(value)
    end
    #  The reference frame is FK4 before 1984, FK5 after it, and ICRS if the equinox is not given, and the equinox is 1950.0 for FK4 and FK4-NO-E, and 2000.0 for FK5
    #  (Sect. 8.3), and the MJD-OBS is that of DATE-OBS if it is not given
    isnothing(radesys) && (radesys = isnothing(equinox) ? "ICRS" : equinox < 1984 ? "FK4" : "FK5")
    isnothing(equinox) && (equinox = radesys in ("FK4", "FK4-NO-E") ? 1950.0 : radesys == "FK5" ? 2000.0 : nothing)
    isnothing(mjdobs) && !isnothing(dateobs) && (mjdobs = datetomjd(dateobs))
    optional(T, value) = isnothing(value) ? nothing : convert(T, value)
    keywords = (; version, name = String(name), naxes = n,
        ctype = peraxis(:ctype, ctype, "", String), cunit = peraxis(:cunit, cunit, "", String), cname = peraxis(:cname, cname, "", String),
        crpix = peraxis(:crpix, crpix, 0.0, Float64), crval = peraxis(:crval, crval, 0.0, Float64), cdelt = peraxis(:cdelt, cdelt, 1.0, Float64),
        crder = peraxis(:crder, crder, 0.0, Float64), csyer = peraxis(:csyer, csyer, 0.0, Float64), crota = zeros(n),
        pc = matrix(:pc, pc, Matrix{Float64}(I, n, n)), cd = isnothing(cd) ? nothing : matrix(:cd, cd, nothing),
        pv = Dict{Tuple{Int, Int}, Float64}(pv), ps = Dict{Tuple{Int, Int}, String}(ps), sip = Dict{String, Float64}(sip), distortions = makedistortions(distortions),
        lonpole = optional(Float64, lonpole), latpole = optional(Float64, latpole), radesys = String(radesys), equinox = optional(Float64, equinox),
        restfrq = optional(Float64, restfrq), restwav = optional(Float64, restwav), specsys = optional(String, specsys), ssysobs = String(ssysobs),
        ssyssrc = optional(String, ssyssrc), velosys = optional(Float64, velosys), zsource = optional(Float64, zsource), velangl = Float64(velangl), dverr = optional(Float64, dverr),
        obsgeo = isnothing(obsgeo) ? nothing : NTuple{3, Float64}(obsgeo), mjdobs = optional(Float64, mjdobs), dateobs = optional(String, dateobs),
        mjdavg = optional(Float64, mjdavg), dateavg = optional(String, dateavg), time = maketime(time), phase = makephase(phase))
    forward, backward = transforms(keywords, tables)
    WCS(values(keywords)..., forward, backward)
end

#  The keywords of a WCS, which are its fields but the transformations
keywordsof(wcs::WCS) = ntuple(i -> getfield(wcs, i), fieldcount(WCS) - 2)

"""
    wcscards(wcs::WCS)

The cards of the keywords of a [`WCS`](@ref), which an HDU writes when the HDU does not have them as they are, i.e., when the WCS was given to the HDU, or is not the
one that its cards describe (Sect. 8). The keywords that have their default values are not written, except WCSAXESa, CRPIXia, CRVALia, and CDELTia, and the
keywords of the observation, which do not have the version code (OBSGEO-X, OBSGEO-Y, OBSGEO-Z, DATE-OBS, MJD-OBS, MJD-AVG, and DATE-AVG), are those of every WCS.
The deprecated CROTAi is not written, and a WCS that has it is an error: it has the PCi_ja matrix.
"""
function wcscards(wcs::WCS)
    any(!iszero, wcs.crota) && throw(ArgumentError("CROTAi is deprecated (Sect. 8.2), and is not written: the WCS of version $(repr(wcs.version)) must have the PCi_j or " *
        "CDi_j matrix instead."))
    a = wcs.version == ' ' ? "" : string(wcs.version)
    cards = Card{<:Any}[]
    add(key, value) = push!(cards, Card(key, value))
    add("WCSAXES" * a, wcs.naxes)
    isempty(wcs.name) || add("WCSNAME" * a, wcs.name)
    for i in 1:wcs.naxes
        isempty(wcs.ctype[i]) || add("CTYPE$i$a", wcs.ctype[i])
        isempty(wcs.cunit[i]) || add("CUNIT$i$a", wcs.cunit[i])
        isempty(wcs.cname[i]) || add("CNAME$i$a", wcs.cname[i])
        add("CRPIX$i$a", wcs.crpix[i])
        add("CRVAL$i$a", wcs.crval[i])
        (isnothing(wcs.cd) || wcs.cdelt[i] != 1.0) && add("CDELT$i$a", wcs.cdelt[i])
        iszero(wcs.crder[i]) || add("CRDER$i$a", wcs.crder[i])
        iszero(wcs.csyer[i]) || add("CSYER$i$a", wcs.csyer[i])
    end
    for i in 1:wcs.naxes, j in 1:wcs.naxes
        if isnothing(wcs.cd)
            wcs.pc[i, j] == (i == j ? 1.0 : 0.0) || add("PC$(i)_$j$a", wcs.pc[i, j])
        else
            iszero(wcs.cd[i, j]) || add("CD$(i)_$j$a", wcs.cd[i, j])
        end
    end
    for ((i, m), value) in sort!(collect(wcs.pv))
        add("PV$(i)_$m$a", value)
    end
    for ((i, m), value) in sort!(collect(wcs.ps))
        add("PS$(i)_$m$a", value)
    end
    isnothing(wcs.lonpole) || add("LONPOLE" * a, wcs.lonpole)
    isnothing(wcs.latpole) || add("LATPOLE" * a, wcs.latpole)
    #  (the reference frame and the equinox that have the defaults of the other are not written)
    wcs.radesys == "ICRS" || add("RADESYS" * a, wcs.radesys)
    isnothing(wcs.equinox) || wcs.equinox == (wcs.radesys in ("FK4", "FK4-NO-E") ? 1950.0 : wcs.radesys == "FK5" ? 2000.0 : nothing) || add("EQUINOX" * a, wcs.equinox)
    isnothing(wcs.restfrq) || add("RESTFRQ" * a, wcs.restfrq)
    isnothing(wcs.restwav) || add("RESTWAV" * a, wcs.restwav)
    isnothing(wcs.specsys) || add("SPECSYS" * a, wcs.specsys)
    wcs.ssysobs == "TOPOCENT" || add("SSYSOBS" * a, wcs.ssysobs)
    isnothing(wcs.ssyssrc) || add("SSYSSRC" * a, wcs.ssyssrc)
    isnothing(wcs.velosys) || add("VELOSYS" * a, wcs.velosys)
    isnothing(wcs.zsource) || add("ZSOURCE" * a, wcs.zsource)
    wcs.velangl == 90.0 || add("VELANGL" * a, wcs.velangl)
    #  (the distortions of Paper IV, the prior ones first, and the largest correction of all of them)
    for ((kind, i), distortion) in sort!(collect(wcs.distortions); by = x -> (x[1][1] == :prior ? 0 : 1, x[1][2]))
        codekey, errorkey, parameterkey = kind == :prior ? ("CPDIS", "CPERR", "DP") : ("CQDIS", "CQERR", "DQ")
        add("$codekey$i$a", distortion.code)
        isnothing(distortion.error) || add("$errorkey$i$a", distortion.error)
        for field in sort!(collect(keys(distortion.parameters)); by = distortionorder)
            add("$parameterkey$i$a", "$field: $(distortionnumber(distortion.parameters[field]))")
        end
    end
    isnothing(wcs.dverr) || add("DVERR" * a, wcs.dverr)
    #  (the keywords of the SIP convention have no version code, and are in the order of the polynomials and the powers)
    order(key) = (m = match(r"^(A|B|AP|BP)_(?:ORDER|(\d+)_(\d+))$", key); (findfirst(==(m[1]), ["A", "B", "AP", "BP"]), isnothing(m[2]) ? -1 : parse(Int, m[2]), isnothing(m[3]) ? 0 : parse(Int, m[3])))
    for key in sort!(collect(keys(wcs.sip)); by = order)
        add(key, endswith(key, "_ORDER") ? Int(wcs.sip[key]) : wcs.sip[key])
    end
    if !isnothing(wcs.obsgeo)
        add("OBSGEO-X", wcs.obsgeo[1])
        add("OBSGEO-Y", wcs.obsgeo[2])
        add("OBSGEO-Z", wcs.obsgeo[3])
    end
    isnothing(wcs.dateobs) || add("DATE-OBS", wcs.dateobs)
    isnothing(wcs.mjdobs) || (!isnothing(wcs.dateobs) && wcs.mjdobs == datetomjd(wcs.dateobs)) || add("MJD-OBS", wcs.mjdobs)
    isnothing(wcs.mjdavg) || add("MJD-AVG", wcs.mjdavg)
    isnothing(wcs.dateavg) || add("DATE-AVG", wcs.dateavg)
    #  (the global time keywords, which have no version code, and the phase keywords of the axes, which have it)
    for key in WCSTIMEORDER
        haskey(wcs.time, key) || continue
        value = wcs.time[key]
        add(key, value isa Float64 && WCSTIMEKEYWORDS[key] == Int ? Int(value) : value)
    end
    for ((kind, i), value) in sort!(collect(wcs.phase); by = x -> (x[1][2], x[1][1] == :zero ? 0 : 1))
        add("$(kind == :zero ? "CZPHS" : "CPERI")$i$a", value)
    end
    cards
end

#  The cards that are written for the WCSs of an HDU, which are the cards of the header, with the cards of a version of the WCS that does not describe the same keywords
#  as the cards of the header replaced by the cards of the WCS: a WCS that was read, and not changed, is written as its cards are (so a file is written as it is read),
#  and a WCS that was given to the HDU has its cards made, which replace those of the version, at the place of the first of them, and are at the end of the header if the
#  header has none. The keywords of the observation, which do not have the version code, replace the cards that have them.
function writewcs(cards::Cards, wcs::NamedTuple)
    isempty(wcs) && return cards
    cards = Card{<:Any}[cards...]
    for w in values(wcs)
        version = w.version
        current = version in wcsversions(cards) ?
            Logging.with_logger(Logging.NullLogger()) do
                wcskeywords(cards, version)
            end : nothing
        !isnothing(current) && keywordsof(w) == values(current) && continue
        generated = wcscards(w)
        indices = [i for (i, card) in enumerate(cards) if (found = wcscard(card.key, i); !isnothing(found) && found.version == version)]
        position = isempty(indices) ? length(cards) + 1 : first(indices)
        #  (the keywords of the SIP convention of a WCS that has the suffix replace those of the header)
        extra = any(hassip, w.ctype) ? [i for (i, card) in enumerate(cards) if occursin(WCSSIPPATTERN, card.key) && !haskey(w.sip, card.key)] : Int[]
        position -= count(<(position), extra)
        deleteat!(cards, sort!(vcat(indices, extra)))
        splice!(cards, position:position - 1, filter(card -> !isnothing(wcscard(card.key, 0)), generated))
        for card in generated
            isnothing(wcscard(card.key, 0)) || continue
            k = findfirst(other -> other.key == card.key, cards)
            if isnothing(k)
                push!(cards, card)
            elseif joinvalue(cards, k) != joinvalue(Card{<:Any}[card], 1)
                cards[k] = card
            end
        end
    end
    cards
end
