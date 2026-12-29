####    The spatial transformations of the pixel coordinates to the world coordinates of the WCS keywords (Sect. 8 of the standard)

#  The linear transformation of the pixel coordinates to the intermediate world coordinates (CRPIX, CDELT, and the PC or CD matrix), the celestial projections and the rotation of
#  the native coordinates (Sect. 8.3), and the assembly of them with the spectral axes, the lookup axes, and the distortions, which are the other files of this directory, into the
#  transformation of a `WCS`.

#  The coordinate types of the longitude and latitude axes of a celestial system, which are the first 4 characters of CTYPEia (Sect. 8.3): RA-- and DEC-,
#  xLON and xLAT, and yzLN and yzLT
const WCSLONGITUDE = r"^(RA--|[A-Z]LON|[A-Z]{2}LN)$"
const WCSLATITUDE = r"^(DEC-|[A-Z]LAT|[A-Z]{2}LT)$"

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

#  The longitude and latitude axes of a celestial system are in degrees (Sect. 8.2). Those of another unit of angle are converted, as WCSLIB does, and their
#  CRVALia, CDELTia, rows of CDi_ja, and CUNITia are then those of degrees
function degrees!(keywords, axes)
    for i in axes
        text = strip(keywords.cunit[i])
        text in ("", "deg") && continue
        given = try
            parseunit(text)
        catch
            nothing
        end
        if !(given isa Unitful.Units && Unitful.dimension(given) == Unitful.NoDims)
            @warn "CUNIT$i is $(repr(text)), but celestial coordinates are in degrees (Sect. 8.2). It is not a unit of angle, so it is read as degrees."
            continue
        end
        factor = Float64(Unitful.ustrip(Unitful.uconvert(u"°", 1.0 * given)))
        @warn "CUNIT$i is $(repr(text)), but celestial coordinates are in degrees (Sect. 8.2). It is converted to degrees."
        keywords.crval[i] *= factor
        keywords.cdelt[i] *= factor
        isnothing(keywords.cd) || (keywords.cd[i, :] .*= factor)
        keywords.cunit[i] = "deg"
    end
    keywords
end

function degrees!(keywords)
    celestial = celestialaxes(keywords)
    isnothing(celestial) ? keywords : degrees!(keywords, celestial[1:2])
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

#  The transformation of the pixel coordinates to the world coordinates of the keywords, and its inverse
function transforms(keywords, tables = nothing)
    naxes = keywords.naxes
    naxes > 0 || throw(ArgumentError("The WCS of version $(repr(keywords.version)) has no axes."))
    celestial = celestialaxes(keywords)
    isnothing(celestial) || degrees!(keywords, celestial[1:2])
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
    elseif !isnothing(celestial) && celestial[3] in ("TNX", "ZPX")
        wat = watdistortion(keywords, celestial[1:2]...)
        isnothing(wat) || (linear = WC.distort(wat) ∘ linear)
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
        projected, code = celestialprojection(keywords, celestial...)
        projection = celestialtransform(projected, celestial[1:2]..., code)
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
#  native longitude of the celestial pole is PVi_3 of the longitude axis, or LONPOLEa, and has the default of Sect. 8.3, and the native latitude, PVi_4, or LATPOLEa,
#  chooses between two solutions. PVi_3 and PVi_4 have precedence over the keywords (Calabretta & Greisen 2002, Sect. 2.5).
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
    ϕp = something(get(keywords.pv, (longitude, 3), nothing), keywords.lonpole, WC.defaultlonpole(ϕ0, δ0, θ0))
    latpole = something(get(keywords.pv, (longitude, 4), nothing), keywords.latpole, Some(nothing))
    αp, δp = WC.nativepole(ϕ0, θ0, α0, δ0, ϕp; latpole)
    #  The reference point is the origin of the plane of the projection, and is moved to the fiducial point only if PVi_0 of the longitude axis is not zero
    #  (Calabretta & Greisen 2002, Sect. 2.5). The default fiducial points of Table 23 are at the origin.
    plane = iszero(get(keywords.pv, (longitude, 0), 0.0)) ? (x = 0.0, y = 0.0) : WC.project(projection)((ϕ = ϕ0, θ = θ0))
    origin = WC.Affine([-plane.x, -plane.y], [1.0 0.0; 0.0 1.0], [1.0, 1.0])
    WC.affine(origin) ∘ WC.project(projection) ∘ WC.rotate(WC.Spherical(ϕ0, θ0, α0, δ0, ϕp, δp, αp, δp))
end
