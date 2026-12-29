####    Spectral axes (Sect. 8.4 of the standard, and Greisen et al. 2006, WCS Paper III)

#  The intermediate world coordinate w of a spectral axis is the world coordinate S of the type of CTYPEia (Table 25 of the standard, Table 1 of Paper III) if the axis is
#  linear, S = S_r + w, which the linear transformation of the WCS makes, and is not made here. The axis that has an algorithm code (Table 26, Table 2 of Paper III)
#  is made by the chain of Sect. 3.4.2: the axis is linearly sampled in the variable X, which the first letter of the code gives, and the third letter gives P,
#  which S is linearly related to, so that
#
#      X = X_r + w dX/dw,   P = P(X),   S = S(P),   where dX/dw = (dP/dS)_r / (dP/dX)_r,   and X_r = X(P(S_r))
#
#  (Eqs. 42 to 47). WorldCoordinates has the conversions of the types and their derivatives, which are composed here since the keywords decide them: CRVAL is S_r, and
#  the rest frequency and wavelength are RESTFRQ and RESTWAV. The conversions are made in the SI units of the types of Table 1, and CRVAL, CDELT, and the
#  matrix are in the units of CUNIT, whose prefixes and alternate units are converted (Sect. 3.1 of Paper III), so the world coordinates are in the units of CUNIT too.

#  The axis that has a detector algorithm, `-GRI` or `-GRA` (Sect. 5 of Paper III), is the chain of Sect. 5.1.2: the grism parameter Γ = tan(γ - γ_r - θ) is linear in w
#  (Eq. 77), the angle γ gives the wavelength (Eq. 70) of a grating, prism, or grism, which is the vacuum wavelength for `-GRI` and the air wavelength for `-GRA`, and the
#  wavelength is converted to the coordinate as above. WorldCoordinates has the grism equation and the chain from w to the wavelength, whose parameters are the PVi_m
#  of the spectral axis i (Table 6 of Paper III).

#  The spectral coordinate types of the first 4 characters of CTYPEia (Table 1 of Paper III): the type of the coordinate S, the associate variable P that it is linearly
#  related to, and its SI unit (`nothing` for the dimensionless types, whose units are not scaled)
const WCSSPECTRAL = Dict(
    "FREQ" => (WC.Frequency, WC.Frequency, u"Hz"),
    "ENER" => (WC.Energy, WC.Frequency, u"J"),
    "WAVN" => (WC.Wavenumber, WC.Frequency, u"m^-1"),
    "VRAD" => (WC.RadioVelocity, WC.Frequency, u"m/s"),
    "WAVE" => (WC.VacuumWavelen, WC.VacuumWavelen, u"m"),
    "VOPT" => (WC.OpticalVelocity, WC.VacuumWavelen, u"m/s"),
    "ZOPT" => (WC.Redshift, WC.VacuumWavelen, nothing),
    "AWAV" => (WC.AirWavelen, WC.AirWavelen, u"m"),
    "VELO" => (WC.RadialVelocity, WC.RadialVelocity, u"m/s"),
    "BETA" => (WC.Beta, WC.RadialVelocity, nothing),
)

#  The variables of the letters of the algorithm codes, X2P, of Table 26: frequency, wavelength, apparent radial velocity, and air wavelength
const WCSSPECTRALVARIABLES = Dict('F' => WC.Frequency, 'W' => WC.VacuumWavelen, 'V' => WC.RadialVelocity, 'A' => WC.AirWavelen)

#  The factor of the units of CUNIT to the SI unit of the spectral coordinate type, which is 1 if CUNIT is not given, and if it is not a unit of the type, with a warning
function spectralscale(cunit::AbstractString, unit, axis::Integer)
    text = strip(cunit)
    (isnothing(unit) || isempty(text)) && return 1.0
    given = try
        parseunit(text)
    catch
        nothing
    end
    if given isa Unitful.Units && Unitful.dimension(given) == Unitful.dimension(unit)
        return Float64(Unitful.ustrip(Unitful.upreferred(1.0 * given)))
    end
    @warn "CUNIT$axis is $(repr(text)), which is not a unit of $(Unitful.dimension(unit)), the dimension of the spectral coordinate type of CTYPE$axis (Table 1 of Paper III). " *
        "It is read as $unit."
    1.0
end

#  The rest frequency and wavelength of the spectral feature: RESTFRQ or RESTWAV, and the other is that of the speed of light (Sect. 3.4.4 of Paper III)
function spectralrest(keywords)
    c = WC.SPEED_OF_LIGHT
    ν0 = !isnothing(keywords.restfrq) ? keywords.restfrq : !isnothing(keywords.restwav) ? c / keywords.restwav : nothing
    λ0 = !isnothing(keywords.restwav) ? keywords.restwav : !isnothing(keywords.restfrq) ? c / keywords.restfrq : nothing
    (ν0, λ0)
end

#  The rest frequency or wavelength that the conversion of two types needs, or `nothing` if it does not: the conversions of a velocity to a frequency are those of the
#  rest frequency, and the conversions of a velocity to a wavelength, the optical velocity, and the redshift are those of the rest wavelength (Tables 3 and 4 of Paper III)
function spectralrestfor(From, To, rest)
    uses(T) = From === T || To === T
    wavelength = uses(WC.VacuumWavelen) || uses(WC.AirWavelen)
    value = (uses(WC.RadioVelocity) || uses(WC.RadialVelocity)) && uses(WC.Frequency) ? rest[1] :
        (uses(WC.RadialVelocity) && wavelength) || uses(WC.OpticalVelocity) || uses(WC.Redshift) ? rest[2] : missing
    ismissing(value) && return nothing
    isnothing(value) && throw(ArgumentError("the conversion of $(WC.spectralsymbol(From)) and $(WC.spectralsymbol(To)) needs the rest frequency or wavelength of " *
        "the spectral feature, but the header does not have RESTFRQ or RESTWAV"))
    value
end

#  The value of a spectral coordinate of a type as that of another type
function spectralconvert(From, To, value, rest)
    From === To && return value
    r = spectralrestfor(From, To, rest)
    convert = isnothing(r) ? WC.redefine(From, To) : WC.redefine(From, To, r)
    only(values(convert(NamedTuple{(WC.spectralsymbol(From),)}((value,)))))
end

#  The derivative of the type To with respect to the type From. The derivative of an air wavelength to the other types are the products of the derivatives through the
#  vacuum wavelength (Sect. 4 of Paper III)
function spectralderivative(From, To, value, rest)
    From === To && return 1.0
    if From === WC.AirWavelen && To !== WC.VacuumWavelen
        λ = spectralconvert(From, WC.VacuumWavelen, value, rest)
        return WC.derivative(WC.AirWavelen, WC.VacuumWavelen, value) * spectralderivative(WC.VacuumWavelen, To, λ, rest)
    elseif To === WC.AirWavelen && From !== WC.VacuumWavelen
        λ = spectralconvert(From, WC.VacuumWavelen, value, rest)
        return WC.derivative(WC.VacuumWavelen, WC.AirWavelen, λ) * spectralderivative(From, WC.VacuumWavelen, value, rest)
    end
    r = spectralrestfor(From, To, rest)
    isnothing(r) ? WC.derivative(From, To, value) : WC.derivative(From, To, value, r)
end

#  The transformation of the intermediate world coordinate w of a non-linear spectral axis to its world coordinate S, which is linearly sampled in X, and is related to
#  P, which S is linearly related to (the types are the type parameters T, X, and P). It has the values at the reference point, X_r and dX/dw, the factor of the units
#  of CUNIT to the SI units, and the rest frequency and wavelength. The input is the NamedTuple `(x = w,)`, and the output is `(S = S,)`.
struct SpectralAlgorithm{T, X, P}
    xr::Float64
    dxdw::Float64
    scale::Float64
    rest::Tuple{Union{Nothing, Float64}, Union{Nothing, Float64}}
end

function (algorithm::SpectralAlgorithm{T, X, P})(coordinate::NamedTuple) where {T, X, P}
    x = algorithm.xr + algorithm.dxdw * algorithm.scale * coordinate.x
    s = spectralconvert(P, T, spectralconvert(X, P, x, algorithm.rest), algorithm.rest)
    (S = s / algorithm.scale,)
end

#  The inverse is the transformation of the world coordinate S to w (Eq. 47)
struct InverseSpectralAlgorithm{T, X, P}
    algorithm::SpectralAlgorithm{T, X, P}
end

function (inverse::InverseSpectralAlgorithm{T, X, P})(coordinate::NamedTuple) where {T, X, P}
    algorithm = inverse.algorithm
    p = spectralconvert(T, P, coordinate.S * algorithm.scale, algorithm.rest)
    x = spectralconvert(P, X, p, algorithm.rest)
    (x = (x - algorithm.xr) / algorithm.dxdw / algorithm.scale,)
end

WC.inverse(algorithm::SpectralAlgorithm) = InverseSpectralAlgorithm(algorithm)
WC.inverse(inverse::InverseSpectralAlgorithm) = inverse.algorithm
WC.outputkeys(::SpectralAlgorithm) = (:S,)
WC.outputkeys(::InverseSpectralAlgorithm) = (:x,)

#  The transformation of the axis of a grating, prism, or grism, from the intermediate world coordinate w to the world coordinate S, with the wavelength Λ, which is
#  the vacuum wavelength for GRI and the air wavelength for GRA, as the intermediary. The transformation to the wavelength is `tilt` of WorldCoordinates, whose
#  input is the NamedTuple `(w = w,)`, so the input and output are those of `SpectralAlgorithm`.
struct GrismAlgorithm{T, P, L, F}
    tilt::F
    scale::Float64
    rest::Tuple{Union{Nothing, Float64}, Union{Nothing, Float64}}
end

function (algorithm::GrismAlgorithm{T, P, L})(coordinate::NamedTuple) where {T, P, L}
    λ = algorithm.tilt((w = coordinate.x * algorithm.scale,)).λ
    s = spectralconvert(P, T, spectralconvert(L, P, λ, algorithm.rest), algorithm.rest)
    (S = s / algorithm.scale,)
end

struct InverseGrismAlgorithm{T, P, L, F}
    algorithm::GrismAlgorithm{T, P, L, F}
end

function (inverse::InverseGrismAlgorithm{T, P, L})(coordinate::NamedTuple) where {T, P, L}
    algorithm = inverse.algorithm
    p = spectralconvert(T, P, coordinate.S * algorithm.scale, algorithm.rest)
    λ = spectralconvert(P, L, p, algorithm.rest)
    (x = WC.inverse(algorithm.tilt)((λ = λ,)).w / algorithm.scale,)
end

WC.inverse(algorithm::GrismAlgorithm) = InverseGrismAlgorithm(algorithm)
WC.inverse(inverse::InverseGrismAlgorithm) = inverse.algorithm
WC.outputkeys(::GrismAlgorithm) = (:S,)
WC.outputkeys(::InverseGrismAlgorithm) = (:x,)

#  The transformation of the non-linear spectral axis i of the keywords, whose CTYPE has the coordinate type of Table 1 and the algorithm code `code`, or `nothing`
#  with a warning if the algorithm is not implemented, or if the code or the keywords are not valid for the type, so that the axis is linear
#  The endings of the spectral CTYPEi of AIPS, which are the reference frame, and the values of SPECSYS that they are. A velocity of a VELREF of more than
#  256 is a radio velocity, and otherwise an optical one
const AIPSFRAMES = Dict("LSR" => "LSRK", "HEL" => "BARYCENT", "OBS" => "TOPOCENT")
const AIPSRADIO = 256

#  Change the coordinate types of AIPS to those of the standard: the projection NCP, which is the SIN projection with PV2_2 = cot δ0 (Calabretta &
#  Greisen 2002, Sect. 6.1.2), and FELO, VELO, and FREQ with a reference frame. Return the SPECSYS of the frame, or nothing
function translate!(ctype::Vector{String}, pv::Dict{Tuple{Int, Int}, Float64}, crval::Vector{Float64}, velref)
    frame = nothing
    for (i, type) in enumerate(ctype)
        coordinate, code = splitctype(type)
        #  (FELO is the optical velocity regularly sampled in frequency, with or without a frame)
        coordinate == "FELO" && isempty(code) && (ctype[i] = "VOPT-F2W")
        haskey(AIPSFRAMES, code) && coordinate in ("FELO", "VELO", "FREQ") || continue
        frame = AIPSFRAMES[code]
        radio = velref isa Integer && velref > AIPSRADIO
        ctype[i] = coordinate == "FELO" ? "VOPT-F2W" : coordinate == "FREQ" ? "FREQ" : radio ? "VRAD" : "VOPT"
    end
    ncp = findall(type -> splitctype(type)[2] == "NCP", ctype)
    latitude = findfirst(i -> occursin(WCSLATITUDE, splitctype(ctype[i])[1]), ncp)
    #  (the projection is not defined for a reference point on the equator)
    if length(ncp) == 2 && !isnothing(latitude) && !iszero(crval[ncp[latitude]])
        j = ncp[latitude]
        for i in ncp
            ctype[i] = first(ctype[i], 4) * "-SIN"
        end
        pv[(j, 1)], pv[(j, 2)] = 0.0, cotd(crval[j])
    end
    frame
end

function spectralaxis(keywords, i::Integer, coordinate::AbstractString, code::AbstractString)
    ctype = rstrip(keywords.ctype[i])
    linear(reason) = (@warn "CTYPE$i is $(repr(ctype)), $reason, so the axis is read as a linear axis."; nothing)
    T, associate, unit = WCSSPECTRAL[coordinate]
    if code == "LOG"
        #  S = S_r exp(w/S_r) (Eq. 5), where the units of S_r and w are those of CUNIT
        iszero(keywords.crval[i]) && return linear("whose logarithmic algorithm needs a reference value that is not zero (Sect. 3.2 of Paper III)")
        return WC.expS(keywords.crval[i])
    end
    code in ("GRI", "GRA") && return grismaxis(keywords, i, T, associate, unit, code, linear)
    m = match(r"^([FWVA])2([FWVA])$", code)
    isnothing(m) && return linear("whose algorithm code $code is not implemented yet")
    X, P = WCSSPECTRALVARIABLES[m[1][1]], WCSSPECTRALVARIABLES[m[2][1]]
    (X !== P && P === associate) || return linear("whose algorithm code $code is not an algorithm of $coordinate, which is linearly related to " *
        "$(WC.spectralsymbol(associate)), the variable that the last letter of the code must be (Sect. 3.4.1 of Paper III)")
    scale = spectralscale(keywords.cunit[i], unit, i)
    rest = spectralrest(keywords)
    try
        #  The reference values: X_r = X(P(S_r)), and dX/dw = (dP/dS)_r / (dP/dX)_r (Eqs. 42 to 45)
        sr = keywords.crval[i] * scale
        pr = spectralconvert(T, P, sr, rest)
        xr = spectralconvert(P, X, pr, rest)
        dxdw = spectralderivative(T, P, sr, rest) / spectralderivative(X, P, xr, rest)
        (isfinite(xr) && isfinite(dxdw) && !iszero(dxdw)) || throw(ArgumentError("the reference value $(keywords.crval[i]) is not valid for the algorithm"))
        SpectralAlgorithm{T, X, P}(xr, dxdw, scale, rest)
    catch e
        e isa ArgumentError || e isa DomainError || rethrow()
        message = e isa ArgumentError ? e.msg : sprint(showerror, e)
        linear(message)
    end
end

#  The transformation of the axis i of a grating, prism, or grism, which has the parameters PVi_m of Table 6 of Paper III: the grating density G (m = 0, in m⁻¹), the order
#  (1), the angle of incidence α (2, in degrees), the index of refraction n_r (3), its derivative n'_r (4, in m⁻¹), the angle ε of the normal to the dispersion plane
#  (5, in degrees), and the angle θ of the detector (6, in degrees). The reference values are those of Eqs. 71, 78, and 80 to 82, where the wavelength is the vacuum
#  wavelength for GRI and the air wavelength for GRA.
function grismaxis(keywords, i::Integer, T, associate, unit, code::AbstractString, linear)
    P, L = associate, code == "GRA" ? WC.AirWavelen : WC.VacuumWavelen
    pv(m, default) = Float64(get(keywords.pv, (i, m), default))
    G, order, α, nr, nrp, ε, θ = pv(0, 0.0), pv(1, 0.0), pv(2, 0.0), pv(3, 1.0), pv(4, 0.0), pv(5, 0.0), pv(6, 0.0)
    scale = spectralscale(keywords.cunit[i], unit, i)
    rest = spectralrest(keywords)
    try
        #  (the denominator of the grism equation must not be zero)
        iszero(G * order / cosd(ε) - nrp * sind(α)) && throw(ArgumentError(
            "the grism has no dispersion, since G m / cos ε - n'_r sin α is zero (PV$(i)_0, PV$(i)_1, PV$(i)_2, and PV$(i)_4, Eq. 70 of Paper III)"))
        sr = keywords.crval[i] * scale
        pr = spectralconvert(T, P, sr, rest)
        λr = spectralconvert(P, L, pr, rest)
        #  dΓ/dw uses dλ/dS = (dλ/dP)(dP/dS) at the reference point (Eqs. 80 to 82)
        dλdS = spectralderivative(P, L, pr, rest) * spectralderivative(T, P, sr, rest)
        tilt = WC.tilt(WC.Grism(G, order, α, nr, nrp, ε, λr), θ; dλdS)
        (isfinite(tilt.γr) && isfinite(tilt.dΓdw) && !iszero(tilt.dΓdw)) || throw(ArgumentError("the reference value $(keywords.crval[i]) is not valid for the grism"))
        GrismAlgorithm{T, P, L, typeof(tilt)}(tilt, scale, rest)
    catch e
        e isa ArgumentError || e isa DomainError || rethrow()
        message = e isa ArgumentError ? e.msg : sprint(showerror, e)
        linear(message)
    end
end
