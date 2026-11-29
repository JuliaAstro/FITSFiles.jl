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
