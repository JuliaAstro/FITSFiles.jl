####    The plate solution of the Digitized Sky Survey (DSS)

#  A header of the DSS has no WCS keywords: the plate solution is the keywords of the plate, PPO3, PPO6, XPIXELSZ, YPIXELSZ, CNPIX1, CNPIX2, the keywords of the center of the plate,
#  PLTRAH, PLTRAM, PLTRAS, PLTDECSN, PLTDECD, PLTDECM, PLTDECS, and the coefficients of the polynomials, AMDX1 to AMDX13 and AMDY1 to AMDY13 (AMDX14 to AMDX20 and AMDY14 to AMDY20 are
#  terms of the color and the magnitude, which are not part of the WCS). Paper IV (Sect. 5.2, Eqs. 27 to 48) translates it to the WCS of the tangent plane, whose linear transformation
#  is that of the plate solution, and whose sequent polynomials of the intermediate pixel coordinates are the residual terms. The translation is the WCS of the header, as if the
#  header had the keywords of it, so it is not written, and the cards of the plate are kept.

const DSSNUMBERS = ["PPO3", "PPO6", "XPIXELSZ", "YPIXELSZ", "CNPIX1", "CNPIX2", "PLTRAH", "PLTRAM", "PLTRAS", "PLTDECD", "PLTDECM", "PLTDECS",
    ("AMDX$m" for m in 1:13)..., ("AMDY$m" for m in 1:13)...]

#  The numbers of the plate solution of the cards, and the sign of the declination, or `nothing` if the cards do not have all of them
function dssvalues(cards::Cards)
    haskey(cards, "AMDX1") || return nothing
    values = Dict{String, Float64}()
    for key in DSSNUMBERS
        value = get(cards, key, nothing)
        value isa Real && !(value isa Bool) || return nothing
        values[key] = Float64(value)
    end
    sign = get(cards, "PLTDECSN", nothing)
    sign isa AbstractString && strip(sign) in ("+", "-") || return nothing
    values, strip(sign) == "-" ? -1.0 : 1.0
end

#  The parameters of the sequent polynomial of the axis, which is the polynomial of the coefficients `C` of the plate (A0 for the longitude axis, B0 for the latitude axis) of Eqs. 29 and 30
#  in the auxiliary variables X and Y of the plate coordinates (Eqs. 47 and 48), which are linear in the intermediate pixel coordinates q (the auxiliary variables of the longitude axis
#  are (X, Y), and those of the latitude axis (Y, X)), and the term of the minus of the intermediate pixel coordinate of the axis, since the plate polynomial is the corrected
#  coordinate and not the correction
function dssparameters(C, own::Integer, X0, Y0, A0, B0)
    x = (X0, -B0[1], A0[2])
    y = (Y0, B0[2], -A0[1])
    auxiliary = own == 1 ? (x, y) : (y, x)
    parameters = Dict{String, Float64}("NAXES" => 2, "NAUX" => 2, "NTERMS" => 14)
    for k in 1:2, (n, value) in enumerate(auxiliary[k])
        parameters["AUX.$k.COEFF.$(n - 1)"] = value
    end
    #  (the powers of the auxiliary variables and the coefficient of each term, where the terms of X² + Y² and X (X² + Y²) are expanded)
    terms = ((1, 0, C[1]), (0, 1, C[2]), (0, 0, C[3]), (2, 0, C[4] + C[7]), (1, 1, C[5]), (0, 2, C[6] + C[7]), (3, 0, C[8] + C[12]), (2, 1, C[9]), (1, 2, C[10] + C[12]),
        (0, 3, C[11]), (5, 0, C[13]), (3, 2, 2C[13]), (1, 4, C[13]))
    for (m, (p, q, coefficient)) in enumerate(terms)
        parameters["TERM.$m.COEFF"] = coefficient
        iszero(p) || (parameters["TERM.$m.AUX.1"] = p)
        iszero(q) || (parameters["TERM.$m.AUX.2"] = q)
    end
    parameters["TERM.14.COEFF"] = -1
    parameters["TERM.14.VAR.$own"] = 1
    parameters
end

#  The keywords of the WCS that the plate solution of the cards translates to, or `nothing` if the cards are not a plate solution (Paper IV, Sect. 5.2)
function dsskeywords(cards::Cards)
    plate = dssvalues(cards)
    isnothing(plate) && return nothing
    v, decsign = plate
    A, B = [v["AMDX$m"] for m in 1:13], [v["AMDY$m"] for m in 1:13]
    #  The plate center (Xc, Yc), the size of a pixel (Rx, Ry), in millimeters, and the point of the plate (X0, Y0) where the linear part of the polynomials is zero (Eqs. 43 and 44)
    Xc, Yc, Rx, Ry = v["PPO3"] / 1000, v["PPO6"] / 1000, v["XPIXELSZ"] / 1000, v["YPIXELSZ"] / 1000
    determinant = A[1] * B[1] - A[2] * B[2]
    X0, Y0 = (A[2] * B[3] - A[3] * B[1]) / determinant, (A[3] * B[2] - A[1] * B[3]) / determinant
    S = sqrt(abs(determinant))
    A0, B0 = -A ./ S, B ./ S
    #  The reference pixel, the matrix, and the scale of the tangent plane (Eqs. 45 to 48, and the CDELT of Sect. 5.2, in degrees)
    crpix = [(Xc - X0) / Rx - (v["CNPIX1"] - 0.5), (Yc + Y0) / Ry - (v["CNPIX2"] - 0.5)]
    pc = [-A0[1] * Rx A0[2] * Ry; -B0[2] * Rx B0[1] * Ry]
    crval = [15 * (v["PLTRAH"] + v["PLTRAM"] / 60 + v["PLTRAS"] / 3600), decsign * (v["PLTDECD"] + v["PLTDECM"] / 60 + v["PLTDECS"] / 3600)]
    distortions = [(:sequent, 1) => (code = "Polynomial", parameters = dssparameters(A0, 1, X0, Y0, A0, B0)),
        (:sequent, 2) => (code = "Polynomial", parameters = dssparameters(B0, 2, X0, Y0, A0, B0))]
    keywordsfrom(; ctype = ["RA---TAN", "DEC--TAN"], cunit = ["deg", "deg"], crpix, crval, cdelt = [-S / 3600, S / 3600], pc, distortions, radesys = "FK5", equinox = 2000.0)
end
