####    The world-coordinate system of an HDU (Sect. 8 of the standard): the `WCS` type, its constructors, and its cards

#  A `WCS` has the keywords of a version of the description, and the transformations of the pixel coordinates to the world coordinates, and the inverse, which `spatial.jl` and the files of
#  the spectral, lookup, distortion, and time axes make from the keywords with WorldCoordinates, which does not know the keywords of FITS. A pixel coordinate is the FITS pixel
#  coordinate, where the first pixel of an axis is 1.0 and the index of the array (Sect. 8.1). The cards of a WCS are made when an HDU is written.

const WC = WorldCoordinates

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
(`strict = false` to `write` writes it as it is).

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
and corrects the intermediate world coordinates with the polynomials of the parameters PVi_m after it. The IRAF projections `TNX` and `ZPX` are the tangent plane and the zenithal polynomial,
whose intermediate world coordinates a polynomial surface of the string of the cards `WATi_nnn` corrects first. The plate solution of the Digitized Sky Survey, whose header has no WCS keywords, is the primary description of the tangent plane that Paper IV translates it to. The distortion functions of Paper IV (Calabretta et al.), `CPDISja` for a correction of the pixel coordinates before the matrix and `CQDISia` for one of the
intermediate pixel coordinates after it, are the polynomial (`Polynomial`, with the record-valued keywords `DPja` and `DQia`) and the lookup in the array of an image extension
of the EXTNAME `WCSDVARR` (`Lookup`), which is made like the table of `-TAB`, from the HDUs of the file. An axis that has another non-linear algorithm or convention is not
implemented yet, and is read as a linear axis, with a warning.

The fields are the keywords:

- `version`, `name` (WCSNAMEa, default `""`), and `naxes`, the number of axes of the WCS (WCSAXESa, default NAXIS or the largest index of the
  keywords, which is more than the number of axes of the array when the WCS has more), and `columns`, the column of the table that has the image of a binary table (one column), or
  the columns of the axes of a pixel list, which are empty for an image (see [Table columns](@ref))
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
- `wat`, the cards `WATi_nnn` of the WAT convention of the `TNX` and `ZPX` projections, which have no version code, with the tuple of the axis `i` and the number `nnn` as the key, and the
  text of the card, not stripped, as the value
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
#  The transformation of a WCS that is made from that of another, by `reframe` or `retime`, whose keywords are not those of its transformation, so its cards cannot be made
abstract type DerivedTransform end

struct WCS{F, B}
    version::Char
    name::String
    naxes::Int
    columns::Vector{Int}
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
    wat::Dict{Tuple{Int, Int}, String}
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

#  A position that the transformation does not define is NaN, which a logarithm, an arcsine, a power, or a rounding to an integer of a number outside of its domain
#  would otherwise throw
function (wcs::WCS)(pixel::AbstractVector{<:Real})
    try
        wcs.forward(pixel)
    catch error
        error isa Union{DomainError, InexactError} || rethrow()
        pixel .* NaN
    end
end

#  The inverse of a `WCS` is the transformation of the world coordinates to the pixel coordinates, and the inverse of that is the `WCS`
WC.inverse(wcs::WCS) = WCS((getfield(wcs, i) for i in 1:fieldcount(WCS) - 2)..., wcs.backward, wcs.forward)

Base.show(io::IO, wcs::WCS) = print(io, "WCS(version ", repr(wcs.version), ", ", wcs.naxes, " axes: ", join(repr.(wcs.ctype), ", "), ")")

WCS(hdu::HDU, version::Char = ' '; tables = nothing) = WCS(getfield(hdu, :cards), version; tables)
function WCS(cards::Cards, version::Char = ' '; tables = nothing)
    keywords = wcskeywords(cards, version)
    forward, backward = transforms(keywords, tables)
    WCS(values(keywords)..., forward, backward)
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
            #  A version that has no axes is not a coordinate system, but keywords of the observation, e.g., RADESYS of a primary header that its extensions inherit (Appendix K)
            keywords.naxes == 0 && continue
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

The keywords are the fields of [`WCS`](@ref): `name`, `naxes`, `ctype`, `cunit`, `cname`, `crpix`, `crval`, `cdelt`, `crder`, `csyer`, `pc`, `cd`, `pv`, `ps`, `sip`, `wat`, `distortions`, `lonpole`,
`latpole`, `radesys`, `equinox`, `restfrq`, `restwav`, `specsys`, `ssysobs`, `ssyssrc`, `velosys`, `zsource`, `velangl`, `dverr`, `obsgeo`, `mjdobs`, `dateobs`, `mjdavg`, and
`dateavg`, and the global time keywords `time`, e.g., `time = ["TIMESYS" => "TT", "MJDREF" => 55197.0]`, and `phase`. The vectors have an element for each axis, and the number of axes, `naxes`, is the length of the longest one, if it is not given. `pv` and `ps` are dictionaries,
or vectors of pairs, whose keys are the tuples of the axis and of the number of the parameter, e.g., `pv = [(2, 1) => 45.0]` for PV2_1, `sip` is the dictionary, or the vector of
pairs, of the keywords of the SIP convention, e.g., `sip = ["A_ORDER" => 2, "A_2_0" => 3.3e-5, "B_ORDER" => 2]`, and `wat` is that of the cards of the WAT convention, e.g., `wat = [(1, 1) => "wtype=tnx lngcor = ..."]`. The deprecated `crota` is not a keyword. The keyword `tables` is the HDU, or the collection of HDUs, that have the coordinate arrays of the axes of the table lookup (`-TAB`), and the distortion arrays of the lookups of
Paper IV. `distortions` is a dictionary, or a vector of pairs, of the key, `(:prior, j)` or `(:sequent, i)`, and a `NamedTuple` of `code`, and optionally `parameters` and `error`, e.g.,
`distortions = [(:prior, 1) => (code = "Polynomial", parameters = ["NAXES" => 1, "NTERMS" => 1, "TERM.1.COEFF" => 1e-5, "TERM.1.VAR.1" => 2])]`.

```julia
WCS(ctype = ["RA---TAN", "DEC--TAN"], crpix = [256.0, 257.0], cdelt = [-0.003, 0.003], crval = [45.83, 63.57], lonpole = 180.0)
```
"""
function WCS(; tables = nothing, kwargs...)
    keywords = keywordsfrom(; kwargs...)
    forward, backward = transforms(keywords, tables)
    WCS(values(keywords)..., forward, backward)
end

#  The keywords of a WCS from the keywords of the constructor, with the default values of the standard
function keywordsfrom(; version::Char = ' ', naxes = nothing, columns = Int[], name = "", ctype = nothing, cunit = nothing, cname = nothing, crpix = nothing, crval = nothing, cdelt = nothing,
    crder = nothing, csyer = nothing, pc = nothing, cd = nothing, pv = Pair{Tuple{Int, Int}, Float64}[], ps = Pair{Tuple{Int, Int}, String}[], sip = Pair{String, Float64}[], wat = Pair{Tuple{Int, Int}, String}[], distortions = Pair{Tuple{Symbol, Int}, NamedTuple}[],
    lonpole = nothing, latpole = nothing, radesys = nothing, equinox = nothing, restfrq = nothing, restwav = nothing, specsys = nothing, ssysobs = "TOPOCENT",
    ssyssrc = nothing, velosys = nothing, zsource = nothing, velangl = 90.0, dverr = nothing, obsgeo = nothing, mjdobs = nothing, dateobs = nothing, mjdavg = nothing, dateavg = nothing,
    time = Pair{String, Any}[], phase = Pair{Tuple{Symbol, Int}, Float64}[])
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
    keywords = (; version, name = String(name), naxes = n, columns = Vector{Int}(columns),
        ctype = peraxis(:ctype, ctype, "", String), cunit = peraxis(:cunit, cunit, "", String), cname = peraxis(:cname, cname, "", String),
        crpix = peraxis(:crpix, crpix, 0.0, Float64), crval = peraxis(:crval, crval, 0.0, Float64), cdelt = peraxis(:cdelt, cdelt, 1.0, Float64),
        crder = peraxis(:crder, crder, 0.0, Float64), csyer = peraxis(:csyer, csyer, 0.0, Float64), crota = zeros(n),
        pc = matrix(:pc, pc, Matrix{Float64}(I, n, n)), cd = isnothing(cd) ? nothing : matrix(:cd, cd, nothing),
        pv = Dict{Tuple{Int, Int}, Float64}(pv), ps = Dict{Tuple{Int, Int}, String}(ps), sip = Dict{String, Float64}(sip), wat = Dict{Tuple{Int, Int}, String}(wat), distortions = makedistortions(distortions),
        lonpole = optional(Float64, lonpole), latpole = optional(Float64, latpole), radesys = String(radesys), equinox = optional(Float64, equinox),
        restfrq = optional(Float64, restfrq), restwav = optional(Float64, restwav), specsys = optional(String, specsys), ssysobs = String(ssysobs),
        ssyssrc = optional(String, ssyssrc), velosys = optional(Float64, velosys), zsource = optional(Float64, zsource), velangl = Float64(velangl), dverr = optional(Float64, dverr),
        obsgeo = isnothing(obsgeo) ? nothing : NTuple{3, Float64}(obsgeo), mjdobs = optional(Float64, mjdobs), dateobs = optional(String, dateobs),
        mjdavg = optional(Float64, mjdavg), dateavg = optional(String, dateavg), time = maketime(time), phase = makephase(phase))
    keywords
end

#  The keywords of a WCS, which are its fields but the transformations
keywordsof(wcs::WCS) = ntuple(i -> getfield(wcs, i), fieldcount(WCS) - 2)

"""
    wcscards(wcs::WCS; form = FITSFiles.ImageForm())

The cards of the keywords of a [`WCS`](@ref), which an HDU writes when the HDU does not have them as they are, i.e., when the WCS was given to the HDU, or is not the
one that its cards describe (Sect. 8). The keywords that have their default values are not written, except WCSAXESa, CRPIXia, CRVALia, and CDELTia, and the
keywords of the observation, which do not have the version code (OBSGEO-X, OBSGEO-Y, OBSGEO-Z, DATE-OBS, MJD-OBS, MJD-AVG, and DATE-AVG), are those of every WCS.
The deprecated CROTAi is not written, and a WCS that has it is an error: it has the PCi_ja matrix.

The keywords have the names of the `form` (see `FITSFiles.key`): the keywords of an image, `ImageForm()`, the default, the image in the column `n` of a binary table,
`BintableForm(n)`, which is the column of the WCS, and the pixel list, `PixelListForm(columns)`, whose axes are the `columns` of the WCS (Table 22 of the standard). The SIP, WAT, and Paper IV distortions have no keywords in a table, and the names of the keywords of a table have
at most eight characters, so a column number that is too long for one is an error.

```julia
wcscards(WCS(; ctype = ["FREQ"], columns = [3]); form = FITSFiles.BintableForm(3))    # 1CTYP3, 1CRPX3, 1CRVL3, 1CDLT3, and WCAX3
```
"""
function wcscards(wcs::WCS; form::WCSForm = ImageForm())
    wcs.forward isa DerivedTransform && throw(ArgumentError("The WCS of version $(repr(wcs.version)) has been converted by `reframe` or `retime`: its keywords are not those of its " *
        "transformation, so its cards cannot be made."))
    any(!iszero, wcs.crota) && throw(ArgumentError("CROTAi is deprecated (Sect. 8.2), and is not written: the WCS of version $(repr(wcs.version)) must have the PCi_j or " *
        "CDi_j matrix instead."))
    checkform(form, wcs)
    a = wcs.version == ' ' ? "" : string(wcs.version)
    cards = Card{<:Any}[]
    #  (the keyword of a key that the form does not have is not written)
    function add(name, value; i = 0, j = 0)
        new = key(form, name, i, j, wcs.version)
        isnothing(new) || push!(cards, Card(new, value))
    end
    add("WCSAXES", wcs.naxes)
    isempty(wcs.name) || add("WCSNAME", wcs.name)
    for i in 1:wcs.naxes
        isempty(wcs.ctype[i]) || add("CTYPE", wcs.ctype[i]; i)
        isempty(wcs.cunit[i]) || add("CUNIT", wcs.cunit[i]; i)
        isempty(wcs.cname[i]) || add("CNAME", wcs.cname[i]; i)
        add("CRPIX", wcs.crpix[i]; i)
        add("CRVAL", wcs.crval[i]; i)
        (isnothing(wcs.cd) || wcs.cdelt[i] != 1.0) && add("CDELT", wcs.cdelt[i]; i)
        iszero(wcs.crder[i]) || add("CRDER", wcs.crder[i]; i)
        iszero(wcs.csyer[i]) || add("CSYER", wcs.csyer[i]; i)
    end
    for i in 1:wcs.naxes, j in 1:wcs.naxes
        if isnothing(wcs.cd)
            wcs.pc[i, j] == (i == j ? 1.0 : 0.0) || add("PC", wcs.pc[i, j]; i, j)
        else
            iszero(wcs.cd[i, j]) || add("CD", wcs.cd[i, j]; i, j)
        end
    end
    for ((i, m), value) in sort!(collect(wcs.pv))
        add("PV", value; i, j = m)
    end
    for ((i, m), value) in sort!(collect(wcs.ps))
        add("PS", value; i, j = m)
    end
    isnothing(wcs.lonpole) || add("LONPOLE", wcs.lonpole)
    isnothing(wcs.latpole) || add("LATPOLE", wcs.latpole)
    #  (the reference frame and the equinox that have the defaults of the other are not written)
    wcs.radesys == "ICRS" || add("RADESYS", wcs.radesys)
    isnothing(wcs.equinox) || wcs.equinox == (wcs.radesys in ("FK4", "FK4-NO-E") ? 1950.0 : wcs.radesys == "FK5" ? 2000.0 : nothing) || add("EQUINOX", wcs.equinox)
    isnothing(wcs.restfrq) || add("RESTFRQ", wcs.restfrq)
    isnothing(wcs.restwav) || add("RESTWAV", wcs.restwav)
    isnothing(wcs.specsys) || add("SPECSYS", wcs.specsys)
    wcs.ssysobs == "TOPOCENT" || add("SSYSOBS", wcs.ssysobs)
    isnothing(wcs.ssyssrc) || add("SSYSSRC", wcs.ssyssrc)
    isnothing(wcs.velosys) || add("VELOSYS", wcs.velosys)
    isnothing(wcs.zsource) || add("ZSOURCE", wcs.zsource)
    wcs.velangl == 90.0 || add("VELANGL", wcs.velangl)
    #  (the distortions of Paper IV, the prior ones first, and the largest correction of all of them)
    for ((kind, i), distortion) in sort!(collect(wcs.distortions); by = x -> (x[1][1] == :prior ? 0 : 1, x[1][2]))
        codename, errorname, parametername = kind == :prior ? ("CPDIS", "CPERR", "DP") : ("CQDIS", "CQERR", "DQ")
        add(codename, distortion.code; i)
        isnothing(distortion.error) || add(errorname, distortion.error; i)
        for field in sort!(collect(keys(distortion.parameters)); by = distortionorder)
            add(parametername, "$field: $(distortionnumber(distortion.parameters[field]))"; i)
        end
    end
    isnothing(wcs.dverr) || add("DVERR", wcs.dverr)
    #  (the cards of the WAT convention, which have no version code, in the order of the axis and the number)
    for ((axis, number), text) in sort!(collect(wcs.wat))
        add("WAT$(axis)_$(lpad(number, 3, '0'))", text)
    end
    #  (the keywords of the SIP convention have no version code, and are in the order of the polynomials and the powers)
    order(name) = (m = match(r"^(A|B|AP|BP)_(?:ORDER|(\d+)_(\d+))$", name); (findfirst(==(m[1]), ["A", "B", "AP", "BP"]), isnothing(m[2]) ? -1 : parse(Int, m[2]), isnothing(m[3]) ? 0 : parse(Int, m[3])))
    for name in sort!(collect(keys(wcs.sip)); by = order)
        add(name, endswith(name, "_ORDER") ? Int(wcs.sip[name]) : wcs.sip[name])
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
    for name in WCSTIMEORDER
        haskey(wcs.time, name) || continue
        value = wcs.time[name]
        add(name, value isa Float64 && WCSTIMEKEYWORDS[name] == Int ? Int(value) : value)
    end
    for ((kind, i), value) in sort!(collect(wcs.phase); by = x -> (x[1][2], x[1][1] == :zero ? 0 : 1))
        add(kind == :zero ? "CZPHS" : "CPERI", value; i)
    end
    cards
end

#  The form of the keywords of a WCS cannot have the keywords that its keys do not have: a table has no distortions, and the columns of a WCS are those of its form
checkform(::ImageForm, wcs::WCS) = nothing
function checkform(form::Union{BintableForm, PixelListForm}, wcs::WCS)
    (isempty(wcs.sip) && isempty(wcs.wat) && isempty(wcs.distortions) && isnothing(wcs.dverr)) || throw(ArgumentError("The WCS of version $(repr(wcs.version)) has the SIP, " *
        "WAT, or Paper IV distortions, which have no keywords in a table (Table 22 of the standard)."))
    form isa PixelListForm && length(form.columns) != wcs.naxes && throw(ArgumentError("The WCS of version $(repr(wcs.version)) has the $(wcs.naxes) axes, but the pixel list has " *
        "the columns $(form.columns)."))
end

#  The forms of the WCSs of an HDU of a type, with the WCSs: the image of an array, which has the keywords of an image, and a table, which has the pixel list for the WCSs that are
#  values of `hdu.wcs`, and the image of a column for those in the `NamedTuple` of a column, whose column is that of the WCS
function wcsforms(S::Type, wcs::NamedTuple)
    forms = Tuple{WCSForm, WCS}[]
    for value in values(wcs)
        if isnothing(columnar(S))
            push!(forms, (ImageForm(), value))
        elseif value isa WCS
            push!(forms, (PixelListForm(value.columns, value.ctype), value))
        else
            for w in values(value)
                push!(forms, (BintableForm(first(w.columns)), w))
            end
        end
    end
    forms
end

#  The cards of the version of a WCS in a form that are owned by it: those of the image, and those of its column, or of the columns of its axes, in a table, which have no column if
#  the keyword is not shared
ownedby(::ImageForm, found::WCSCard) = true
ownedby(form::BintableForm, found::WCSCard) = found.column == form.column
ownedby(form::PixelListForm, found::WCSCard) = found.column == 0 || found.column in form.columns

#  The WCS of an image has its version in the header if the header has the cards or the plate solution of the DSS, and that of a table has them if it has the cards
haswcs(::ImageForm, cards::Cards, version::Char, indices) = version in wcsversions(cards)
haswcs(::WCSForm, cards::Cards, version::Char, indices) = !isempty(indices)

#  The cards of a header that a WCS replaces in an image, which are those of the keywords of the SIP convention and of the WAT convention that the WCS has not, if it has the suffix
#  or the code
function staleindices(::ImageForm, cards::Cards, w::WCS)
    stale = Int[]
    any(hassip, w.ctype) && append!(stale, [i for (i, card) in enumerate(cards) if occursin(WCSSIPPATTERN, card.key) && !haskey(w.sip, card.key)])
    any(ctype -> splitctype(ctype)[2] in ("TNX", "ZPX"), w.ctype) && append!(stale, [i for (i, card) in enumerate(cards) if !isnothing(watkey(card.key)) && !haskey(w.wat, watkey(card.key))])
    stale
end
staleindices(::WCSForm, cards::Cards, w::WCS) = Int[]

#  The cards that are written for the WCSs of an HDU, which are the cards of the header, with the cards of a version of the WCS that does not describe the same keywords
#  as the cards of the header replaced by the cards of the WCS: a WCS that was read, and not changed, is written as its cards are (so a file is written as it is read),
#  and a WCS that was given to the HDU has its cards made, which replace those of the version, at the place of the first of them, and are at the end of the header if the
#  header has none. The keywords of the observation, which do not have the version code, replace the cards that have them, and have one value in a header, so the WCSs that
#  have a different value of the global keywords of the time are an error.
function writewcs(S::Type, cards::Cards, wcs::NamedTuple)
    isempty(wcs) && return cards
    cards = Card{<:Any}[cards...]
    globals = Dict{String, Any}()
    #  The WCSs of an HDU that inherits keywords of the primary header are made from them too, so they are not changed if they are the same as the cards and the inherited cards make
    inherited = get(task_local_storage(), WCSINHERITED, Card[])
    for (form, w) in wcsforms(S, wcs)
        replacewcs!(cards, w, form, globals, inherited)
    end
    cards
end

function replacewcs!(cards::Vector{<:Card{<:Any}}, w::WCS, form::WCSForm, globals::Dict{String, Any}, inherited::Vector{<:Card{<:Any}} = Card[])
    version = w.version
    owned(card) = (found = parse(form, card.key); !isnothing(found) && found.version == version && ownedby(form, found))
    indices = findall(owned, cards)
    if haswcs(form, cards, version, indices)
        #  The keywords of the version that a list of cards has, or nothing if it cannot make them
        function readkeywords(list)
            try
                #  (the cards are read as those of a file are, whose problems are warnings, though they are read while the HDU is written)
                task_local_storage(STRICTWRITE, nothing) do
                    Logging.with_logger(Logging.NullLogger()) do
                        degrees!(wcskeywords(list, version; form))
                    end
                end
            catch e
                e isa InterruptException && rethrow()
                nothing
            end
        end
        #  The WCS is that of the cards, or of the cards and the cards that the HDU inherits, if the HDU is written in a file, which has the primary HDU
        same(list) = (current = readkeywords(list); !isnothing(current) && keywordsof(w) == values(current))
        unchanged = same(cards) ? cards : nothing
        if isnothing(unchanged) && !isempty(inherited)
            joined = Card{<:Any}[cards..., filter(card -> !haskey(cards, card.key), inherited)...]
            same(joined) && (unchanged = joined)
        end
        if !isnothing(unchanged)
            #  the cards are written as they are, and their problems are those of the header that is written
            Logging.with_logger(Logging.NullLogger()) do
                wcskeywords(unchanged, version; form)
            end
            return
        end
    end
    generated = wcscards(w; form)
    for card in generated
        (isnothing(parse(form, card.key)) && card.key in WCSTIMEORDER) || continue
        haskey(globals, card.key) && globals[card.key] != card.value && throw(ArgumentError("The WCSs of the header have the global keyword $(card.key) with the values " *
            "$(repr(globals[card.key])) and $(repr(card.value)), but it has one value."))
        globals[card.key] = card.value
    end
    position = isempty(indices) ? length(cards) + 1 : first(indices)
    extra = staleindices(form, cards, w)
    position -= count(<(position), extra)
    deleteat!(cards, sort!(vcat(indices, extra)))
    splice!(cards, position:position - 1, filter(card -> !isnothing(parse(form, card.key)), generated))
    for card in generated
        isnothing(parse(form, card.key)) || continue
        k = findfirst(other -> other.key == card.key, cards)
        if isnothing(k)
            push!(cards, card)
        elseif joinvalue(cards, k) != joinvalue(Card{<:Any}[card], 1)
            cards[k] = card
        end
    end
    nothing
end
