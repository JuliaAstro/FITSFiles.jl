#  The conventions of the distortions of the celestial axes that are polynomials, whose transformations are the polynomial distortions of WorldCoordinates: the SIP convention
#  (Shupe et al. 2005, "The SIP Convention for Representing Distortion in FITS Image Headers"), which is the suffix `-SIP` of the coordinate types of the longitude and latitude
#  axes, e.g., `RA---TAN-SIP`, and corrects the pixel coordinates before the linear transformation, and the TPV convention (the FITS registry, "TPV World Coordinate System"),
#  which is the algorithm code `TPV` in place of `TAN`, and corrects the intermediate world coordinates after it.

#  The suffix of the coordinate type of an axis of the SIP convention
const WCSSIPSUFFIX = "-SIP"
hassip(ctype::AbstractString) = length(rstrip(ctype)) == 12 && endswith(rstrip(ctype), WCSSIPSUFFIX)

#  The correction of an axis of the SIP convention, which is the polynomial of the pixel offsets u = p₁ - CRPIX₁ and v = p₂ - CRPIX₂ of the powers p + q from 2 to the order,
#  whose coefficients are the keywords A_p_q for the longitude axis and B_p_q for the latitude axis, and are zero if the header does not have them (Eqs. 2 and 3)
function sippolynomial(keywords, letter::AbstractString, crpix)
    key = letter * "_ORDER"
    haskey(keywords.sip, key) || throw(ArgumentError("The SIP convention of the CTYPEs that end in -SIP needs $key, but the header does not have it."))
    order = Int(keywords.sip[key])
    order >= 2 || throw(ArgumentError("$key is $order, which must be an integer of 2 or more (SIP convention)."))
    powers = [(p, q) for p in 0:order for q in 0:order - p if p + q >= 2]
    WC.PolynomialDistortion(Tuple(crpix), (1.0, 1.0), Float64[get(keywords.sip, "$(letter)_$(p)_$q", 0.0) for (p, q) in powers],
        Float64[k == 1 ? p : q for (p, q) in powers, k in 1:2])
end

#  The distortion of the SIP convention of the longitude axis and the latitude axis, which both are corrected by the polynomials of both
function sipdistortion(keywords, longitude::Integer, latitude::Integer)
    crpix = (keywords.crpix[longitude], keywords.crpix[latitude])
    A, B = sippolynomial(keywords, "A", crpix), sippolynomial(keywords, "B", crpix)
    n = keywords.naxes
    WC.Distortions(ntuple(j -> j == longitude ? A : j == latitude ? B : nothing, n), ntuple(j -> j in (longitude, latitude) ? (longitude, latitude) : nothing, n))
end

#  The terms of the polynomial of the TPV convention, which are the numbers of the parameters PVi_m from 0 to 39: the powers of x and y, and of r = √(x² + y²), which is the
#  last term of the odd degrees: m = 0 is 1, 1 and 2 are x and y, 3 is r, 4 to 6 are x², xy, and y², 7 to 10 are x³, x²y, xy², and y³, 11 is r³, and so on to the degree 7
const TPVTERMS = let
    terms = Tuple{Int, Int, Int}[(0, 0, 0)]
    for degree in 1:7
        for p in degree:-1:0
            push!(terms, (p, degree - p, 0))
        end
        isodd(degree) && push!(terms, (0, 0, degree))
    end
    Tuple(terms)
end

#  The correction of the intermediate world coordinate of an axis of the TPV convention, which is the polynomial of the parameters PVi_m of the axis, less the coordinate,
#  since the correction is added to it: the independent variables are the coordinate of the axis first, and the other coordinate second, and r is their radius
function tpvpolynomial(keywords, axis::Integer)
    terms = length(TPVTERMS)
    coefficient(m) = get(keywords.pv, (axis, m), m == 1 ? 1.0 : 0.0) - (m == 1 ? 1.0 : 0.0)
    WC.PolynomialDistortion((0.0, 0.0), (1.0, 1.0), (0.0,), (0.5,), [1.0 1.0], [2.0 2.0], Float64[coefficient(m) for m in 0:terms - 1],
        Float64[k == 1 ? TPVTERMS[m + 1][1] : TPVTERMS[m + 1][2] for m in 0:terms - 1, k in 1:2], Float64[TPVTERMS[m + 1][3] for m in 0:terms - 1, k in 1:1])
end

#  The distortion of the TPV convention of the longitude axis and the latitude axis, which the polynomial of the latitude axis has the other way round (Sect. 2 of the registry)
function tpvdistortion(keywords, longitude::Integer, latitude::Integer)
    n = keywords.naxes
    WC.Distortions(ntuple(j -> j == longitude ? tpvpolynomial(keywords, longitude) : j == latitude ? tpvpolynomial(keywords, latitude) : nothing, n),
        ntuple(j -> j == longitude ? (longitude, latitude) : j == latitude ? (latitude, longitude) : nothing, n))
end


####    The distortions of Paper IV (Calabretta et al., "Representations of distortions in FITS world coordinate systems")

#  A distortion corrects an axis by a function of some of the axes, before the matrix, which corrects the pixel coordinates p (prior, CPDISja, Eq. 3), or after it, which corrects
#  the intermediate pixel coordinates q (sequent, CQDISia, Eq. 4). The code of the function is 'Polynomial' (Sect. 3.1), or 'Lookup' (Sect. 3.4), and the parameters are the
#  record-valued keywords DPja and DQia, 'field-specifier: float', which `WCS` keeps as the field-specifier and the float. The cubic-spline and B-spline functions (Sects. 3.2 and
#  3.3) are not defined by the paper.

#  The distortions of a WCS from a dictionary, or a vector of pairs, of the kind of the correction, :prior or :sequent, and the axis, and a `NamedTuple` of the code, and
#  the parameters, which are a dictionary of the field-specifier and the value, and the largest correction
function makedistortions(given)
    made = Dict{Tuple{Symbol, Int}, WCSDISTORTION}()
    for (key, specification) in given
        (key isa Tuple{Symbol, Integer} && key[1] in (:prior, :sequent) && key[2] >= 1) || throw(ArgumentError(
            "The keys of the distortions of a WCS are (:prior, j) or (:sequent, i), for the axis j or i, but a key is $(repr(key))."))
        (specification isa NamedTuple && haskey(specification, :code)) || throw(ArgumentError(
            "The distortion $(repr(key)) of a WCS is a NamedTuple of the code, and optionally the parameters and the largest correction, but it is $(repr(specification))."))
        made[(key[1], Int(key[2]))] = (code = String(specification.code), error = isnothing(get(specification, :error, nothing)) ? nothing : Float64(specification.error),
            parameters = Dict{String, Float64}(get(specification, :parameters, Pair{String, Float64}[])))
    end
    made
end

#  The order of the parameters of a distortion that are written: the fixed parameters of the axes (Sect. 2.5), the auxiliary variables, and the terms (Sect. 3.1), with the indices
distortionorder(field::AbstractString) = [(t = tryparse(Int, token); isnothing(t) ? (0, get(DISTORTIONFIELDS, token, 99), token) : (1, t, "")) for token in split(field, '.')]
const DISTORTIONFIELDS = Dict("NAXES" => 0, "AXIS" => 1, "OFFSET" => 2, "SCALE" => 3, "EXTVER" => 4, "NAUX" => 5, "AUX" => 6, "NTERMS" => 7, "TERM" => 8, "COEFF" => 9,
    "POWER" => 10, "VAR" => 11)
#  The number of a parameter, which is an integer if it is
distortionnumber(value::Real) = isinteger(value) && abs(value) < 1e15 ? string(Int(value)) : repr(value)

#  The prior and the sequent distortions of the keywords, each of which is a `Distortions` of WorldCoordinates, or `nothing` if there is none
function paper4distortions(keywords, tables)
    map((:prior, :sequent)) do kind
        corrections, axes = Any[nothing for _ in 1:keywords.naxes], Any[nothing for _ in 1:keywords.naxes]
        for ((k, j), distortion) in sort!(collect(keywords.distortions); by = first)
            (k == kind && j <= keywords.naxes) || continue
            made = distortionfunction(keywords, kind, j, distortion, tables)
            isnothing(made) || ((corrections[j], axes[j]) = made)
        end
        all(isnothing, corrections) ? nothing : WC.Distortions(Tuple(corrections), Tuple(axes))
    end
end

#  The distortion function of the axis j of the kind, and the axes of its independent variables, or `nothing` if it has none (NAXES of the parameters is 0 if it is not given, which
#  is no correction, Sect. 2.5.1), and a code that is not implemented is a warning
function distortionfunction(keywords, kind::Symbol, j::Integer, distortion, tables)
    name, record = kind == :prior ? ("CPDIS$j", "DP$j") : ("CQDIS$j", "DQ$j")
    parameters = distortion.parameters
    number(field, default) = get(parameters, field, default)
    function integer(field, default)
        value = number(field, default)
        (isinteger(value) && value >= 0) || throw(ArgumentError("$record has $field of $value, which must be a non-negative integer (Paper IV, Table 3)."))
        Int(value)
    end
    if !(distortion.code in ("Polynomial", "Lookup"))
        @warn "$name is $(repr(distortion.code)), a distortion function that is not implemented yet, so it is not used."
        return nothing
    end
    N̂ = integer("NAXES", 0)
    N̂ == 0 && return nothing
    axes = ntuple(n̂ -> integer("AXIS.$n̂", n̂), N̂)
    (allunique(axes) && all(1 .<= axes .<= keywords.naxes)) || throw(ArgumentError("$record has the axes $(join(axes, ", ")) of its independent variables, which must be different " *
        "axes of the $(keywords.naxes) axes of the WCS (Paper IV, Sect. 2.5.1)."))
    if distortion.code == "Polynomial"
        K, M = integer("NAUX", 0), integer("NTERMS", 0)
        polynomial = WC.PolynomialDistortion(ntuple(n̂ -> number("OFFSET.$n̂", 0.0), N̂), ntuple(n̂ -> number("SCALE.$n̂", 1.0), N̂),
            ntuple(k -> number("AUX.$k.COEFF.0", 0.0), K), ntuple(k -> number("AUX.$k.POWER.0", 1.0), K),
            Float64[number("AUX.$k.COEFF.$n̂", 0.0) for k in 1:K, n̂ in 1:N̂], Float64[number("AUX.$k.POWER.$n̂", 1.0) for k in 1:K, n̂ in 1:N̂],
            Float64[number("TERM.$m.COEFF", 1.0) for m in 1:M], Float64[number("TERM.$m.VAR.$n̂", 0.0) for m in 1:M, n̂ in 1:N̂], Float64[number("TERM.$m.AUX.$k", 0.0) for m in 1:M, k in 1:K])
        return polynomial, axes
    end
    isnothing(tables) && throw(ArgumentError("$name is \"Lookup\", whose distortion array is in an image extension of another HDU of the file, which is not given."))
    extver = integer("EXTVER", 1)
    found = [hdu for hdu in tablehdus(tables) if hdu isa HDU{Image} && strip(string(get(getfield(hdu, :cards), "EXTNAME", ""))) == "WCSDVARR" &&
        wholenumber(getfield(hdu, :cards), "EXTVER", 1) == extver]
    length(found) == 1 || throw(ArgumentError("The file has $(isempty(found) ? "no" : "more than one") image extension with the EXTNAME \"WCSDVARR\" and the EXTVER $extver, " *
        "which $name needs (Paper IV, Sect. 3.4)."))
    cards, C = getfield(only(found), :cards), Float64.(collect(only(found).data))
    ndims(C) == N̂ || throw(ArgumentError("The distortion array of $name has $(ndims(C)) axes, but $record has NAXES of $N̂ (Paper IV, Sect. 3.4)."))
    #  (the reference pixel, the step, and the image pixel of the array, which have the defaults of the WCS keywords)
    crpix, cdelt, crval = ntuple(n̂ -> Float64(get(cards, "CRPIX$n̂", 0.0)), N̂), ntuple(n̂ -> Float64(get(cards, "CDELT$n̂", 1.0)), N̂), ntuple(n̂ -> Float64(get(cards, "CRVAL$n̂", 0.0)), N̂)
    all(!iszero, cdelt) || throw(ArgumentError("The distortion array of $name has CDELT of 0, which must not be (Paper IV, Sect. 3.4)."))
    WC.GridDistortion(crpix, cdelt, crval, C), axes
end


####    The WAT convention of the TNX and ZPX projections (NOAO/IRAF; the FITS registry, "TNX World Coordinate System" and "ZPX World Coordinate System")

#  The algorithm codes TNX and ZPX are the tangent plane, TAN, and the zenithal polynomial, ZPN, projections of the intermediate world coordinates (ξ, η), in degrees, that a
#  polynomial surface corrects first: ξ' = ξ + lngcor(ξ, η) and η' = η + latcor(ξ, η). The surfaces, and the coefficients projp0 to projp5 of ZPN (the parameters PVi_m of Paper II), are
#  in the string that the cards WATi_nnn of the axis i have, which are joined in the order of nnn without anything between them, since a number or a name may be divided between the
#  cards. The string is `name = value` pairs, and the value of a surface is a list in double quotes of the numbers: the type (1 is Chebyshev, 2 is Legendre, and 3 is a simple
#  polynomial), the orders in ξ and η, the cross terms (0 is none, 1 is all, and 2 is half), the limits ξmin, ξmax, ηmin, and ηmax, and the coefficients C_mn, with m the faster
#  index.

#  The WATi_nnn card of a key, as the axis and the number, or `nothing`
function watkey(key::AbstractString)
    m = match(WCSWATPATTERN, key)
    isnothing(m) ? nothing : (parse(Int, m[1]), parse(Int, m[2]))
end

#  The `name = value` pairs of the string of the axis, which are the cards of the axis joined, and the name is lower case
function watpairs(wat::AbstractDict, axis::Integer)
    text = join(wat[key] for key in sort!(collect(filter(key -> key[1] == axis, keys(wat)))))
    Dict{String, String}(lowercase(m[1]) => something(m[2], m[3]) for m in eachmatch(r"(\w+)\s*=\s*(?:\"([^\"]*)\"|(\S+))", text))
end

#  The coefficients of the monomials x^0, x^1, ... of the first `n` Chebyshev (1) or Legendre (2) polynomials, which SpecialPolynomials has
function orthogonalmonomials(kind::Integer, n::Integer)
    family = kind == 1 ? SpecialPolynomials.ChebyshevT : SpecialPolynomials.Legendre
    [Polynomials.coeffs(convert(Polynomials.Polynomial, Polynomials.basis(family, k))) for k in 0:n - 1]
end

#  The powers (m, n) of the terms of a surface of the orders, in the order of its coefficients, which have m as the faster index (the cross terms 0 are the terms of one power
#  that is zero, 1 are all of them, and 2 are those of the sum of the powers less than the larger order)
function watterms(xorder::Integer, yorder::Integer, xterms::Integer)
    limit = max(xorder, yorder) - 1
    [(m, n) for n in 0:yorder - 1 for m in 0:xorder - 1 if xterms == 1 || (xterms == 0 && (m == 0 || n == 0)) || (xterms == 2 && m + n <= limit)]
end

#  The correction of the axis, which is the surface of the name `lngcor` or `latcor` of the string, as a polynomial distortion of (ξ, η), or `nothing` if the string has none: the
#  simple polynomial has the monomials of ξ and η, and the Chebyshev and Legendre polynomials have those of ξ and η that the limits normalize to (-1, 1) (the auxiliary
#  variables), whose polynomials are expanded
function watsurface(pairs::AbstractDict, name::AbstractString, axis::Integer)
    haskey(pairs, name) || return nothing
    numbers = [parse(Float64, replace(m.match, r"[dD]" => "E")) for m in eachmatch(r"[-+]?(?:\d+\.?\d*|\.\d+)(?:[eEdD][-+]?\d+)?", pairs[name])]
    length(numbers) >= 8 || throw(ArgumentError("The $name of WAT$axis has $(length(numbers)) numbers, but a surface has at least the type, the orders, the cross terms, and the limits."))
    integers = numbers[1:4]
    all(isinteger, integers) || throw(ArgumentError("The $name of WAT$axis has the type, orders, and cross terms $(join(integers, ", ")), which must be integers."))
    kind, xorder, yorder, xterms = Int.(integers)
    (kind in 1:3 && xterms in 0:2 && xorder >= 1 && yorder >= 1) || throw(ArgumentError("The $name of WAT$axis has the type $kind, the orders $xorder and $yorder, " *
        "and the cross terms $xterms, but the type is 1, 2, or 3, the orders are 1 or more, and the cross terms are 0, 1, or 2."))
    ξmin, ξmax, ηmin, ηmax = numbers[5:8]
    coefficients = numbers[9:end]
    terms = watterms(xorder, yorder, xterms)
    length(terms) == length(coefficients) || throw(ArgumentError("The $name of WAT$axis has $(length(coefficients)) coefficients, but its orders $xorder and $yorder " *
        "and cross terms $xterms have $(length(terms))."))
    if kind == 3
        return WC.PolynomialDistortion((0.0, 0.0), (1.0, 1.0), coefficients, Float64[k == 1 ? m : n for (m, n) in terms, k in 1:2])
    end
    (ξmax != ξmin && ηmax != ηmin) || throw(ArgumentError("The $name of WAT$axis has the same minimum and maximum limit, which normalize the variables."))
    monomials = orthogonalmonomials(kind, max(xorder, yorder))
    accumulated = Dict{Tuple{Int, Int}, Float64}()
    for ((m, n), coefficient) in zip(terms, coefficients), i in 0:m, j in 0:n
        value = coefficient * monomials[m + 1][i + 1] * monomials[n + 1][j + 1]
        iszero(value) || (accumulated[(i, j)] = get(accumulated, (i, j), 0.0) + value)
    end
    powers = sort!(collect(keys(accumulated)))
    x0, dx, y0, dy = (ξmax + ξmin) / 2, (ξmax - ξmin) / 2, (ηmax + ηmin) / 2, (ηmax - ηmin) / 2
    WC.PolynomialDistortion((0.0, 0.0), (1.0, 1.0), (-x0 / dx, -y0 / dy), (1.0, 1.0), [1 / dx 0.0; 0.0 1 / dy], ones(2, 2),
        Float64[accumulated[power] for power in powers], zeros(length(powers), 2), Float64[power[k] for power in powers, k in 1:2])
end

#  The distortion of the TNX and ZPX axes: the surfaces of the longitude and latitude axes, which both are functions of (ξ, η), or `nothing` if they have none
function watdistortion(keywords, longitude::Integer, latitude::Integer)
    lng = watsurface(watpairs(keywords.wat, longitude), "lngcor", longitude)
    lat = watsurface(watpairs(keywords.wat, latitude), "latcor", latitude)
    isnothing(lng) && isnothing(lat) && return nothing
    none = WC.PolynomialDistortion((0.0, 0.0), (1.0, 1.0), Float64[], zeros(0, 2))
    n = keywords.naxes
    WC.Distortions(ntuple(j -> j == longitude ? something(lng, none) : j == latitude ? something(lat, none) : nothing, n),
        ntuple(j -> j in (longitude, latitude) ? (longitude, latitude) : nothing, n))
end

#  The keywords and the code of the projection of the celestial axes of the code: the TPV code is the tangent plane whose parameters PVi_m are the coefficients of the distortion,
#  TNX is the tangent plane, and ZPX is the zenithal polynomial whose parameters are projp0 to projp5 of the string of the axes, which the latitude axis has first
function celestialprojection(keywords, longitude::Integer, latitude::Integer, code::AbstractString)
    code == "TPV" && return merge(keywords, (; pv = Dict{Tuple{Int, Int}, Float64}())), "TAN"
    code == "TNX" && return keywords, "TAN"
    code == "ZPX" || return keywords, code
    pairs = merge(watpairs(keywords.wat, longitude), watpairs(keywords.wat, latitude))
    pv = Dict{Tuple{Int, Int}, Float64}(k => v for (k, v) in keywords.pv if k[1] != latitude)
    for m in 0:5
        haskey(pairs, "projp$m") || continue
        value = tryparse(Float64, replace(pairs["projp$m"], r"[dD]" => "E"))
        isnothing(value) && throw(ArgumentError("projp$m of WAT$latitude is $(repr(pairs["projp$m"])), which must be a number."))
        pv[(latitude, m)] = value
    end
    merge(keywords, (; pv)), "ZPN"
end
