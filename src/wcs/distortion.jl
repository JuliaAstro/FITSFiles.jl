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
        get(getfield(hdu, :cards), "EXTVER", 1) == extver]
    length(found) == 1 || throw(ArgumentError("The file has $(isempty(found) ? "no" : "more than one") image extension with the EXTNAME \"WCSDVARR\" and the EXTVER $extver, " *
        "which $name needs (Paper IV, Sect. 3.4)."))
    cards, C = getfield(only(found), :cards), Float64.(collect(only(found).data))
    ndims(C) == N̂ || throw(ArgumentError("The distortion array of $name has $(ndims(C)) axes, but $record has NAXES of $N̂ (Paper IV, Sect. 3.4)."))
    #  (the reference pixel, the step, and the image pixel of the array, which have the defaults of the WCS keywords)
    crpix, cdelt, crval = ntuple(n̂ -> Float64(get(cards, "CRPIX$n̂", 0.0)), N̂), ntuple(n̂ -> Float64(get(cards, "CDELT$n̂", 1.0)), N̂), ntuple(n̂ -> Float64(get(cards, "CRVAL$n̂", 0.0)), N̂)
    all(!iszero, cdelt) || throw(ArgumentError("The distortion array of $name has CDELT of 0, which must not be (Paper IV, Sect. 3.4)."))
    WC.GridDistortion(crpix, cdelt, crval, C), axes
end
