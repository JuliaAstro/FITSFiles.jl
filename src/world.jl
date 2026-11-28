####    The transformation of the pixel coordinates to the world coordinates of the WCS keywords (Sect. 8 of the standard)

#  The transformation is made by WorldCoordinates, which does not know the keywords of FITS: the keywords of a WCS (see `WCSKeywords`) give the
#  parameters of its transforms, which are composed here. A pixel coordinate is the FITS pixel coordinate, where the first pixel of an axis is 1.0 and the
#  index of the array (Sect. 8.1).

const WC = WorldCoordinates

#  The coordinate types of the longitude and latitude axes of a celestial system, which are the first 4 characters of CTYPEia (Sect. 8.3): RA-- and DEC-,
#  xLON and xLAT, and yzLN and yzLT
const WCSLONGITUDE = r"^(RA--|[A-Z]LON|[A-Z]{2}LN)$"
const WCSLATITUDE = r"^(DEC-|[A-Z]LAT|[A-Z]{2}LT)$"

"""
    WCS(keywords::WCSKeywords)

The transformation of the pixel coordinates of an array to its world coordinates, which the keywords of a world-coordinate system (WCS) of the header of an
HDU describe (Sect. 8 of the standard), and its inverse. A `WCS` is called with the vector of the pixel coordinates, one for each axis of the WCS, and
returns the vector of the world coordinates, e.g., `wcs(hdu)([10.0, 20.0])` for an image with two axes; the first pixel of an axis has the pixel coordinate 1.0, as the
first index of an array does. `inverse(wcs)` is the transformation of the world coordinates to the pixel coordinates.

[`wcs`](@ref) makes it from the header of an HDU. The keywords are those of [`WCSKeywords`](@ref), which are checked as they are there.

The transformation is the linear transformation of the pixel coordinates to the intermediate world coordinates (CRPIX, CDELT, and the PC or CD matrix, or
CROTA of old headers, Eqs. 9 to 11), and then the world coordinates, which are the intermediate world coordinates and the reference value (CRVAL) of
a linear axis, and the celestial coordinates (α, δ) of the pair of axes of a celestial system, which are the projection of the intermediate world
coordinates by the algorithm code of CTYPEia, e.g., `RA---TAN` and `DEC--TAN`, and the rotation of the native coordinates, whose parameters are CRVAL, LONPOLE, LATPOLE, and PVi_m
(Sect. 8.3). The projections are those of Table 23 of the standard; a pair of axes whose types have no algorithm code is linear. An axis that has a non-linear
algorithm that is not a celestial projection, e.g., `FREQ-F2W`, is not implemented yet, and is read as a linear axis, with a warning.

The fields are the `keywords` and the `forward` and `backward` transformations.
"""
struct WCS{F, B}
    keywords::WCSKeywords
    forward::F
    backward::B
end

(wcs::WCS)(pixel::AbstractVector{<:Real}) = wcs.forward(pixel)

#  The inverse of a `WCS` is the transformation of the world coordinates to the pixel coordinates, and the inverse of that is the `WCS`
WC.inverse(wcs::WCS) = WCS(wcs.keywords, wcs.backward, wcs.forward)

Base.show(io::IO, wcs::WCS) = print(io, "WCS(", wcs.keywords, ")")

#  The coordinate type and the algorithm code of CTYPEia, which has the code in characters 6 to 8 if the fifth is a hyphen (Sect. 8.2), or an empty code
function splitctype(ctype::AbstractString)
    text = rstrip(ctype)
    length(text) >= 6 && text[5] == '-' ? (text[1:4], rstrip(text[6:min(end, 8)])) : (text, "")
end

#  The axes of the celestial system and their algorithm code, which are the longitude and latitude axes with the same algorithm code, or `nothing` (Sect. 8.3). An
#  axis that has only one of them, or different codes, is linear, with a warning.
function celestialaxes(keywords::WCSKeywords)
    types = splitctype.(keywords.ctype)
    longitude = findall(t -> occursin(WCSLONGITUDE, t[1]) && !isempty(t[2]), types)
    latitude = findall(t -> occursin(WCSLATITUDE, t[1]) && !isempty(t[2]), types)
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

function WCS(keywords::WCSKeywords)
    naxes = keywords.naxes
    naxes > 0 || throw(ArgumentError("The WCS of version $(repr(keywords.version)) has no axes."))
    celestial = celestialaxes(keywords)
    #  The axes that have a non-linear algorithm are not implemented yet, and a coordinate type that is longer than 8 characters is a convention of a distortion
    #  (e.g., RA---TAN-SIP), which is not implemented yet either
    for (i, ctype) in enumerate(keywords.ctype)
        #  (the axes of a longitude or a latitude that are not a pair have been warned about)
        celestialaxis = (!isnothing(celestial) && i in celestial[1:2]) || (!isempty(splitctype(ctype)[2]) &&
            (occursin(WCSLONGITUDE, splitctype(ctype)[1]) || occursin(WCSLATITUDE, splitctype(ctype)[1])))
        coordinate, code = splitctype(ctype)
        length(rstrip(ctype)) > 8 && @warn "CTYPE$i is $(repr(rstrip(ctype))), which has a convention of a distortion that is not implemented yet, so it is not used."
        celestialaxis || isempty(code) || @warn "CTYPE$i is $(repr(rstrip(ctype))), whose algorithm code $code is not implemented yet, so the axis is read as a linear axis."
    end

    #  The linear transformation of the pixel coordinates to the intermediate world coordinates, where the CD form has the scale, and the PC form has CDELT
    matrix, scale = isnothing(keywords.cd) ? (pixelmatrix(keywords, celestial), keywords.cdelt) : (keywords.cd, ones(naxes))
    linear = WC.affine_inv(WC.Affine(keywords.crpix, matrix, scale))
    #  The world coordinates of a linear axis are the intermediate world coordinates and the reference value, and those of a celestial axis are the rotation
    offset = copy(keywords.crval)
    isnothing(celestial) || (offset[celestial[1]] = offset[celestial[2]] = 0.0)
    #  (the reference value is added by an Affine of the opposite shift, the identity, and the unit scale)
    forward = WC.affine_inv(WC.Affine(-offset, Matrix{Float64}(I, naxes, naxes), ones(naxes))) ∘ linear
    if !isnothing(celestial)
        forward = WC.onaxes(WC.inverse(celestialtransform(keywords, celestial...)), celestial[1:2], (:x, :y)) ∘ forward
    end
    WCS(keywords, forward, WC.inverse(forward))
end

#  The matrix of the pixel to intermediate world coordinates with the rotation of the old headers, CROTAi of the latitude axis, which the standard translates
#  as Eq. 187 of Calabretta & Greisen (2002), with λ = CDELT2/CDELT1, if the header has no PC or CD keywords
function pixelmatrix(keywords::WCSKeywords, celestial)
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
function celestialtransform(keywords::WCSKeywords, longitude::Integer, latitude::Integer, code::AbstractString)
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

"""
    wcs(hdu::HDU, version = ' ')

The [`WCS`](@ref), which is the transformation of the pixel coordinates to the world coordinates, of the version of the world-coordinate system of the header of an
HDU, or `nothing` if the header does not have the version (see [`wcsversions`](@ref)). The primary description has a blank version, and an alternative description
has a letter from `'A'` to `'Z'` (Sect. 8.2.1 of the standard).
"""
wcs(hdu::HDU, version::Char = ' ') = version in wcsversions(hdu) ? WCS(WCSKeywords(hdu, version)) : nothing
