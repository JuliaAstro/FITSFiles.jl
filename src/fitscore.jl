####    FITS type    ####

"""
    verifyposition(hdu, j)

Warn if the `j`th HDU of a FITS file is not what the standard requires of its position (Sect. 3.1): the first HDU is the
primary HDU, whose header begins with SIMPLE, and the HDUs after it are conforming extensions, whose headers begin with
XTENSION, and so do not have SIMPLE (Sect. 3.4.3). A file that has HDUs that are not in this order is read and written as it
is. Return the HDU. The EXTEND keyword of the primary header is advisory (Sect. 4.4.2.1), so it is not verified.
"""
function verifyposition(hdu::HDU, j::Integer)
	simple = haskey(getfield(hdu, :cards), "SIMPLE")
	if j == 1 && !simple
		@problem "The first HDU of a FITS file must be the primary HDU, which has SIMPLE (Sect. 3.1), but it is an " *
			"extension, which has XTENSION. It is read as it is."
	elseif j > 1 && simple
		@problem "HDU $j of a FITS file has SIMPLE, but only the first HDU is a primary HDU (Sects. 3.1 and 3.4.3): " *
			"the HDUs after it are conforming extensions, which have XTENSION. It is read as it is."
	end
	hdu
end

#  The type of the HDU of a header that begins with SIMPLE, which the primary array is, for the comparison of the names of the HDUs: the
#  primary array is equivalent to an IMAGE extension, and a type of HDU that is not defines its own
primarytype(::Type{<:AbstractHDU}) = "IMAGE"

"""
    verifyname(hdus)

Warn if the last HDU of the vector `hdus` has the same type, EXTNAME, EXTVER, and EXTLEVEL as an HDU before it. It is
recommended that the combination of these keywords is unique in each HDU of a FITS file that has them (Sect. 4.4.2.6 of
the standard). The type of an HDU is the value of its XTENSION, and the primary array is equivalent to an IMAGE extension,
but random groups are not: their type is GROUPS. An absent EXTVER or EXTLEVEL is 1, and the HDUs that have none of the three keywords are not compared. The HDUs are read
and written as they are. Return the HDUs.
"""
function verifyname(hdus::AbstractVector)
	isempty(hdus) && return hdus
	hdu = last(hdus)
	named(hdu) = any(haskey(getfield(hdu, :cards), key) for key in NAMEKEYS)
	named(hdu) || return hdus
	function signature(hdu)
		cards = getfield(hdu, :cards)
		type = haskey(cards, "XTENSION") ? rstrip(string(cards["XTENSION"])) : primarytype(typeofhdu(hdu))
		(type, extname(hdu), extver(hdu), extlevel(hdu))
	end
	for j = 1:(length(hdus)-1)
		if named(hdus[j]) && signature(hdus[j]) == signature(hdu)
			type, name, version, level = signature(hdu)
			@warn "HDU $(length(hdus)) of a FITS file has the same type $type, EXTNAME $(repr(name)), EXTVER $version, " *
				"and EXTLEVEL $level as HDU $j (Sect. 4.4.2.6): it is recommended that the combination is unique. " *
				"It is read as it is."
			break
		end
	end
	hdus
end

#  The last HDU of the file inherits the primary header (INHERIT = T), which should have a null primary array, so that the keywords of an array, e.g., BSCALE and BZERO,
#  are not inherited by mistake (Appendix K), which is a warning, as the order of the names is
function verifyinherit(hdus::AbstractVector)
	length(hdus) > 1 || return hdus
	cards, primary = getfield(last(hdus), :cards), getfield(first(hdus), :cards)
	if get(cards, "INHERIT", false) === true && haskey(primary, "SIMPLE") && get(primary, "NAXIS", 0) > 0
		@warn "HDU $(length(hdus)) of a FITS file has INHERIT = T, but the primary HDU has an array, whose NAXIS is $(primary["NAXIS"]): " *
			"INHERIT should only be used with a null primary array, so that the keywords of an array, e.g., BSCALE and BZERO, are not inherited " *
			"by mistake (Appendix K). It is read as it is."
	end
	hdus
end

#  If one HDU has CHECKSUM or DATASUM, every HDU is strongly recommended to have them (Sect. 4.4.2.7), which `standard = :fitsv4` checks
verifysums(::Nothing, hdus::AbstractVector) = verifysums(getfield(last(hdus), :standard), hdus)
verifysums(name::Symbol, hdus::AbstractVector) = verifysums(Standard(name), hdus)
verifysums(::Standard, hdus::AbstractVector) = hdus
function verifysums(::FITSv4, hdus::AbstractVector)
	summed = map(hdu -> any(key -> haskey(getfield(hdu, :cards), key), CHECKSUMKEYS), hdus)
	#  (the first HDU that differs from those before it)
	last(summed) != first(summed) && allequal(view(summed, 1:length(summed)-1)) &&
		@warn "HDU $(length(hdus)) of a FITS file $(last(summed) ? "has" : "lacks") CHECKSUM or DATASUM, unlike the HDUs before it, but every HDU " *
			"of a file that has them should have them (Sect. 4.4.2.7). It is read as it is."
	hdus
end

"""
    specialrecords(io, n)

Return true, with a warning, if the bytes of `io` that follow the `n`th HDU are special records (Sect. 3.5 of the standard), and
move to the end of `io`. Special records are the blocks after the last HDU, which do not meet the requirements of a conforming
extension, so that the first eight bytes of them are not `XTENSION`. The first eight bytes of the header of an HDU after the first
are `XTENSION`, and `SIMPLE  ` is read as an HDU that is in the wrong place (see [`verifyposition`](@ref)). The special records are
not read, and are not written.
"""
function specialrecords(io::IO, n::Integer)
	pos = position(io)
	head = String(read(io, 8))
	seek(io, pos)
	head in ("XTENSION", "SIMPLE  ") && return false
	nbytes = unreadbytes(io)
	nbytes == typemax(Int) && (nbytes = length(read(io)); seek(io, pos))
	@warn "The $nbytes bytes after HDU $n of the file are special records (Sect. 3.5 of the standard), because they do not " *
		"begin with XTENSION. They are not read, and are not written."
	seekend(io)
	true
end

"""
	fits(io::IO; <keywords>)
	fits(filename::AbstractString; <keywords>)

Open and read a FITS file, returning a vector of header-data units (HDUs). The first HDU is the primary HDU and the
others are extensions (Sect. 3.1 of the standard), and a file whose HDUs are not in this order is read with a warning.
The special records after the last HDU (Sect. 3.5), whose use is restricted, are not read, and are not written, with a warning.

An extension whose header has `INHERIT = T` inherits the keywords of the primary header (Appendix K), which are not added to its header, but are looked up with
`hdus[j, key]`, `get(hdus, j, key, default)`, and `haskey(hdus, j, key)` (see [`Base.get(hdus::AbstractVector{<:HDU}, j::Integer, key::AbstractString, default)`](@ref)), so that a file is written as it was read. INHERIT should only be used with a null primary array (NAXIS = 0), so that the keywords of an array are not inherited by mistake (Appendix K), which is a warning when the file is read or written.
The WCSs of such an extension (`hdu.wcs`) are made from its cards and the keywords of the observation of the primary header that it does not have, which are the frame and the
rest of the spectrum (EQUINOXa, RADESYSa, SPECSYSa, SSYSOBSa, SSYSSRCa, VELOSYSa, ZSOURCEa, VELANGLa, RESTFRQa, and RESTWAVa), the date and the position of the observation (DATE-OBS, MJD-OBS,
DATE-AVG, MJD-AVG, and OBSGEO-X, -Y, and -Z), and the global keywords of the time (e.g., TIMESYS and MJDREF), but not the keywords of an axis, which are those of the array of the extension.
The cards of the extension are not changed, and a file is written as it was read, but an extension that is written without its primary HDU has the cards of the keywords that its WCSs inherited.

A file that is compressed as a whole, e.g., `image.fits.gz`, is uncompressed when it is read, whatever its name is, since it is known by the first bytes of the file: those of a gzip stream (RFC 1952),
a file that `compress` makes (`image.fits.Z`), bzip2 (`image.fits.bz2`), xz (`image.fits.xz`), or a zip file (`image.zip`). The
files of gzip and `compress` are read by FITSFiles, and those of bzip2, xz, and zip are read when the package that uncompresses them is loaded (`using CodecBzip2`, `using CodecXz`, and `using ZipArchives`),
which is an `ArgumentError` that says so if it is not. A zip file is read if it has one file, or one file that has a FITS name (`.fits`, `.fit`, or `.fts`). The file is
read from memory, so its HDUs are not lazy, and `access = :mapped`, which reads a file as it is, is an `ArgumentError` for it. The file is not changed, and an HDU that is written is
written uncompressed. A file of several gzip streams is the bytes of all of them (see [`FITSFiles.gunzip`](@ref) and [`FITSFiles.uncompress`](@ref)). This is a compression of the whole file and not of the data of an HDU,
which is `ZImage` and `ZTable` (Sect. 10 of the standard).

A file whose name is a URL of the scheme `http`, `https`, `ftp`, or `file` is downloaded (by the `Downloads` library, which follows redirects and uses the proxies of the environment) to a
temporary file, which is read as a file is, so its data are lazy, or mapped, and the file is compressed or not. The temporary file is removed when Julia exits. It is an `ArgumentError` if the file cannot be
downloaded. The whole file is downloaded, and the HDUs of a file are not read from the server as they are accessed.

The default data structure for Random and Bintable HDUs is a named tuple of arrays.

A complex value of a binary table that has a NaN as its real or its imaginary part is undefined, and is `missing`. It is written as a NaN in both
parts, so data that are changed are written with the bytes of that NaN, which may not be those of the file, e.g., `NaN + 0im`,
but the data that are not changed are written as they are in the file.

A string of a binary table ends at the first NUL, and does not have the spaces at its end, which fill its field (Sect. 7.3.3.1). The bytes of a
string that are not ASCII text characters, i.e., that are not 32 to 126, are read as they are, with a warning for the field, but data that are
changed are not written with them, since the standard has only those characters, unless `check = false` is given to `write`, which is so for the characters of
an ASCII table too.
A string cannot be `missing`.

The data of the HDUs of a file are not read until they are accessed (`hdu.data`), so that a file is scanned quickly, e.g., to
[`info`](@ref) its HDUs, and `size(hdu)` is the size of the data from the header. They are read from the file when they are first accessed, and are kept, so a change to the array is
not lost, and the file must not have been modified since it was read, which is an `ArgumentError`. An HDU that is written is written with the data
as they are in the file, unless they were accessed and were changed, which are written from memory (see [`Base.write(io::IO, hdu::HDU)`](@ref)). The keyword `access` chooses how the data of a file are accessed: `:lazy`
is this default, `:memory` reads all of the data at once, and `:mapped` maps the data of the primary HDU, the IMAGE extensions, the conforming
HDUs, random groups, and the fixed-width fields of binary tables, so that `hdu.data` is a read-only array that reads only the values that are indexed (see [`mapdata`](@ref) and [`Base.read(io::IO, ::Type{HDU})`](@ref)).
A compressed image or table is written as it was read, however it is read, unless its data are changed.

# Keywords

- `checksum::Bool=false`: verify the DATASUM and CHECKSUM keywords of each HDU, with a warning if a sum is not the sum
  of the data or of the HDU (Sect. 4.4.2.7 of the standard)
- `record::Bool=false`: structure the data as a list of records
- `standard::Symbol`: the standard that the cards and the compressed images and tables are read with, `:cfitsio`, `:fitsv4`, or `:lenient`. A card is read as `parse(Card, image)` reads it, so only those of the syntax of the FITS Standard are read with `:fitsv4`. `:lenient` reads whatever can be read, and logs no warnings,
  also when the data are read later: each HDU is read with the standard of its header, as if `standard` were not given. A file that cannot be read, e.g., whose data
  are cut short, is still an error, and `checksum = true` still warns. It is not a keyword of `HDU` or `write`. If `standard` is not given it is that which the keyword `STANDARD` of each header
  records, or `:cfitsio` (see [`Base.write(io::IO, hdu::HDU)`](@ref)). One that is not that which `STANDARD` records is followed, with a warning. With `:fitsv4`, what the FITS Standard 4.0 does not have is a warning, e.g., a BUNIT of `JY`, which AIPS writes, or a convention such as SIP or TPV
- `scale::Bool=true`: apply the scale and zero keywords to the data; the data of a BSCALE of 1 and a BZERO of 0 are the stored
  values, e.g., the integers of an integer image, and the scaled values of 32- and 64-bit integers are `Float64`; an image of the offsets of Table 11 of the
  standard (BSCALE of 1 and BZERO of 2^15, 2^31, or 2^63 for 16-, 32-, or 64-bit integers, or -128 for bytes) is
  an array of `UInt16`, `UInt32`, `UInt64`, or `Int8`, and so is the array of random groups, and a parameter that has
  the PSCALn of 1 and the PZEROn of the offsets; floating-point data with a scale and a zero that are not 1 and 0 are a `FITSFiles.ScaledArray`,
  which has them. With `standard = :cfitsio`, a BSCALE or BZERO that is a string is not used, as CFITSIO has it, except that of a compressed image
- `units::Union{Bool, Module}=true`: the units in the comment of a number are the units of the value (`true` is Unitful, or the module `DynamicQuantities` when it is loaded), unless
  false
"""
function fits(io::IO; kwds...)
	#  A lenient read logs no warnings, neither those of the HDUs nor those of the file
	get(kwds, :standard, nothing) === LENIENT && return silence(() -> fits(io; kwds..., standard = nothing))
	#  A file that is compressed as a whole is uncompressed, and read from memory
	kind = io isa Union{IOStream, IOBuffer} ? wholecompression(io) : nothing
	if !isnothing(kind)
		get(kwds, :access, :lazy) == :mapped && throw(ArgumentError("The data of an HDU can only be mapped from a file that is not " *
			"compressed, and the file is compressed ($kind). Uncompress it, or read it with `access = :lazy` or `:memory`, which read it from memory."))
		return fits(IOBuffer(wholefile(io, kind)); kwds...)
	end
	hdus = HDU{<:AbstractHDU}[]
	#  The WCSs that have a -TAB axis are made when all of the HDUs are read, since the table of the axis is in another HDU, and may follow it
	task_local_storage(TABLATER, true) do
		while !eof(io)
			!isempty(hdus) && specialrecords(io, length(hdus)) && break
			push!(hdus, verifyposition(read(io, HDU; kwds...), length(hdus) + 1))
			verifyname(hdus)
			verifyinherit(hdus)
			verifysums(nothing, hdus)
		end
		inheritwcs!(hdus)
		maketables!(hdus)
	end
	hdus
end

function fits(file::AbstractString; kwds...)
	#  A remote file is downloaded, and read from the file that it is downloaded to
	isurl(file) && return fits(downloadfile(file); kwds...)
	io = open(file)
	hdus = fits(io; kwds...)
	close(io)
	hdus
end

"""
    Base.write(io::IO, hdus::AbstractVector{<:HDU})
    Base.write(filename::AbstractString, hdus::AbstractVector{<:HDU})

Write a vector of header-data units (HDUs), of any type of HDU, e.g., the `Vector{HDU{Primary}}` of `[HDU(data, cards)]`, to a file, with an
error if the first HDU is not a primary HDU or a later one is (Sect. 3.1 of the standard), before anything is written, unless `check = false` is given, which
is a warning (see [`Base.write(io::IO, hdu::HDU)`](@ref)). A file is written to a file next to it, which replaces it when the HDUs are written, so that a file is not
changed by a write that fails. The keywords `checksum::Bool=false`, which sets the DATASUM and CHECKSUM keywords of each HDU, and `standard` are those of
[`Base.write(io::IO, hdu::HDU)`](@ref). The data of the HDUs of a file that are not read are
copied from the file, so the vector is not written to that file, which is an `ArgumentError` that leaves the file as it is.
"""
function Base.write(io::IO, hdus::AbstractVector{<:HDU}; kwds...)
    #  The order of the HDUs is a problem that is an error, unless the check is turned off (see `problem`), before anything is written
    task_local_storage(STRICTWRITE, get(kwds, :check, true) ? :file : nothing) do
        for (j, hdu) in enumerate(hdus)
            verifyname(view(hdus, 1:j))
            verifyinherit(view(hdus, 1:j))
            #  (the write of the sums gives them to every HDU)
            get(kwds, :checksum, false) || verifysums(get(kwds, :standard, nothing), view(hdus, 1:j))
            verifyposition(hdu, j)
        end
    end
    for (j, hdu) in enumerate(hdus)
        #  the WCSs of an HDU that inherits keywords of the primary header are the same as its cards and the inherited cards make, so only those that are changed are written (see `writewcs`)
        task_local_storage(WCSINHERITED, inheritedwcscards(hdus, j)) do
            write(io, hdu; kwds...)
        end
    end
end

#  The methods for a `Vector` and a `SubArray` of HDUs, which are more specific than `Base.write(::IO, ::Array)` and `Base.write(::IO, ::StridedArray)`
#  for a vector of a type of HDU, e.g., `Vector{HDU{Primary}}`, which the method for an `AbstractVector` is not more specific than
Base.write(io::IO, hdus::Vector{<:HDU}; kwds...) = invoke(write, Tuple{IO, AbstractVector{<:HDU}}, io, hdus; kwds...)
Base.write(io::IO, hdus::SubArray{<:HDU, 1}; kwds...) = invoke(write, Tuple{IO, AbstractVector{<:HDU}}, io, hdus; kwds...)

function Base.write(file::AbstractString, hdus::AbstractVector{<:HDU}; kwds...)
    #  The data that are not read are read from their file when they are written, which opening the file for writing empties
    for (j, hdu) in enumerate(hdus)
        source = filesource(getfield(hdu, :data))
        #  (the data that were read and changed are written from memory, and not from the file)
        !isnothing(source) && !isnothing(filesource(getfield(changeddata(hdu), :data))) && isfile(file) && isfile(source.origin) && samefile(file, source.origin) && throw(ArgumentError(
            "The data of HDU $j are not read, or are not changed since they were read, and are read from $(source.origin), which opening it for writing empties. Write to another file."))
    end
    #  The HDUs are written to a file next to the file, which replaces it when they are written, so that a problem of an HDU, which is an error unless the
    #  check is turned off (see `problem`), does not leave the file empty or with some of the HDUs
    tmp = tempname(dirname(abspath(file)); cleanup = false)
    try
        open(io -> write(io, hdus; kwds...), tmp, write = true)
        mv(tmp, file; force = true)
    catch
        rm(tmp; force = true)
        rethrow()
    end
end

"""
	info(hdus::AbstractVector{<:HDU})

Briefly describe the list of header-data units (HDUs).
"""
function info(hdus::AbstractVector{<:HDU})
	typ  = rpad("HDU",   INFOTYPELEN)
	nam  = rpad("Name",  INFONAMELEN)
	ver  = lpad("Ver",   INFOVERSLEN)
	crd  = lpad("Cards", INFOCARDLEN)
	ltyp = lpad("Type",  INFOTYPELEN-1)
	siz  = "Shape"
	print(stdout, " #    $typ  $nam  $ver  $crd   $ltyp   $siz")
	print(stdout, "\n")
	for (j, hdu) in enumerate(hdus)
		info(hdu, j)
	end
end

function Base.show(io::IO, ::MIME"text/plain", hdus::AbstractVector{<:HDU})
	typ  = rpad("HDU",   INFOTYPELEN)
	nam  = rpad("Name",  INFONAMELEN)
	ver  = lpad("Ver",   INFOVERSLEN)
	crd  = lpad("Cards", INFOCARDLEN)
	ltyp = lpad("Type",  INFOTYPELEN-1)
	siz  = "Shape"
	print(io, " #    $typ  $nam  $ver  $crd   $ltyp   $siz")
	print(io, "\n")
	for (j, hdu) in enumerate(hdus)
		cards = getfield(hdu, :cards)
		N = datadims(cards)
		typ = rpad(typeofhdu(hdu), INFOTYPELEN)
		nam = rpad(extname(hdu), INFONAMELEN)
		ver = lpad(extver(hdu), INFOVERSLEN)
		crd = lpad(length(cards), INFOCARDLEN)
		siz = join([string(keyvalue(cards, "NAXIS$j", 0))
				for j ∈ firstaxis(typeofhdu(hdu)):N], " × ")
		eltype = lpad(datatype(cards), INFOTYPELEN)
		print(io, "$(lpad(j, 3))   $typ  $nam  $ver  $crd  $eltype   $siz")
		if j != length(hdus)
			print(io, "\n")
		end
	end
end

####    Dictionary-like key function for HDUs

function Base.haskey(hdus::AbstractVector{<:HDU}, key::Type{<:AbstractHDU})::Bool
	for hdu in hdus
		if typeofhdu(hdu) == key
			return true
		end
	end
	false
end

function Base.getindex(hdus::AbstractVector{<:HDU}, key::Type{<:AbstractHDU})::HDU
	for hdu in hdus
		if typeofhdu(hdu) == key
			return hdu
		end
	end
	throw(KeyError(key))
end

function Base.getindex(hdus::AbstractVector{<:HDU}, name::U)::HDU where
	U<:Union{AbstractString, Symbol}

	hdu = namedhdu(hdus, name)
	isnothing(hdu) && throw(KeyError(name))
	hdu
end

"""
    hdus[name]
    hdus[name, version]

Return the HDU of the vector `hdus` whose EXTNAME is `name`, without regard to the case, which is the first HDU of that name
if the name is not unique. With a `version`, return the HDU whose EXTVER is `version`, where an absent EXTVER is 1
(Sect. 4.4.2.6 of the standard). A `KeyError` is raised if there is no such HDU.
"""
function Base.getindex(hdus::AbstractVector{<:HDU}, name::U, version::Integer)::HDU where
	U<:Union{AbstractString, Symbol}

	for hdu in hdus
		if uppercase(extname(hdu)) == uppercase(string(name)) && extver(hdu) == version
			return hdu
		end
	end
	throw(KeyError((name, version)))
end

#  The first HDU whose EXTNAME is the name, without regard to the case, or nothing
function namedhdu(hdus::AbstractVector{<:HDU}, name::Union{AbstractString, Symbol})
	upname = uppercase(string(name))
	for hdu in hdus
		!isnothing(naming(hdu, "EXTNAME")) && uppercase(extname(hdu)) == upname && return hdu
	end
	nothing
end

"""
    get(hdus, name, fallback = "")
    get(hdus, names, fallbacks)

Return the first HDU of the vector `hdus` whose EXTNAME is `name`, without regard to the case, or, if there is none, the first HDU whose EXTNAME is the
name `fallback`, or `nothing` if there is neither. An empty `fallback` is no fallback. With a `Vector` or a tuple of names, return the vector of the HDUs
of the names, which is `nothing` for a name that has no HDU, and an error if the names and the fallbacks have different lengths.
"""
function Base.get(hdus::AbstractVector{<:HDU}, name::U, default::V = "")::Union{HDU, Nothing}  where
	{U<:Union{AbstractString, Symbol}, V<:Union{AbstractString, Symbol}}

	value = namedhdu(hdus, name)
	isnothing(value) && !isempty(string(default)) ? namedhdu(hdus, default) : value
end

#  The names are a Vector or a non-empty tuple, of strings or symbols, so that the method is not ambiguous with the methods of Base for the indexes of an array
const HDUNAME = Union{AbstractString, Symbol}
function Base.get(hdus::AbstractVector{<:HDU}, names::Union{Vector{<:HDUNAME}, Tuple{HDUNAME, Vararg{HDUNAME}}}, defaults::Union{Vector, Tuple})::Vector
	length(names) == length(defaults) || throw(DimensionMismatch("The names and the defaults have different lengths."))
	[get(hdus, name, default) for (name, default) in zip(names, defaults)]
end

####    Lookup of a keyword with the inheritance of the primary header (Appendix K)

#  The keywords of the primary header that an extension does not inherit: those of the primary array (the mandatory keywords, the random groups, and EXTEND), those of
#  the checksums, which are of the HDU that has them, and the commentary cards (Appendix K), whose first one a lookup by key would find
const NOTINHERITED = ["SIMPLE", "BITPIX", "NAXIS", "EXTEND", "GROUPS", "PCOUNT", "GCOUNT", "DATASUM", "CHECKSUM", "END", "COMMENT", "HISTORY", ""]
const NAXISINDEX   = r"^NAXIS[1-9][0-9]{0,2}$"

#  The cards of the primary HDU, if HDU `j` of the file inherits them (INHERIT = T), and the primary HDU is the first HDU, or nothing
function inheritedcards(hdus::AbstractVector{<:HDU}, j::Integer)
	j > 1 || return nothing
	get(hdus[j].cards, "INHERIT", false) === true || return nothing
	primary = hdus[1].cards
	haskey(primary, "SIMPLE") ? primary : nothing
end

#  The cards of the primary HDU where a lookup of the key in HDU `j` goes after the cards of the HDU, or nothing
function inheritedcards(hdus::AbstractVector{<:HDU}, j::Integer, key::AbstractString)
	upkey = uppercase(rstrip(key))
	(upkey in NOTINHERITED || occursin(NAXISINDEX, upkey)) && return nothing
	inheritedcards(hdus, j)
end

"""
    hdus[j, key]
    get(hdus, j, key, default)
    haskey(hdus, j, key)

Return the value of the keyword `key` of HDU `j` of the vector `hdus`, which is a FITS file, with the keywords that the HDU inherits from the primary HDU, which are looked up
if the HDU does not have the keyword, and the HDU has `INHERIT = T` (Sect. 4.4.2.6 and Appendix K of the standard). The primary HDU is the first HDU, and its header is not changed by
the lookup, nor is the header of HDU `j`, so that the inherited cards are not written with the HDU. A keyword of the HDU has priority over that of the primary HDU, and the keywords of the
primary array (SIMPLE, BITPIX, NAXIS, NAXISn, EXTEND, and GROUPS, PCOUNT, and GCOUNT of random groups), the checksums (DATASUM and CHECKSUM), and the
commentary cards (COMMENT, HISTORY, and blank) are not inherited. `get` returns `default` and `haskey` is `false` if neither header has the keyword, and `hdus[j, key]` is a `KeyError`.
The primary HDU does not inherit, nor does an HDU of a file whose first HDU is not a primary HDU (the header of which has no SIMPLE).

# Examples

```julia
hdus = fits("file.fits")     # a null primary HDU that has OBSERVER, and an IMAGE extension with INHERIT = T
hdus[2, "OBSERVER"]          # the OBSERVER of the primary HDU, unless the extension has its own
get(hdus, 2, "TELESCOP", "") # "" if neither HDU has TELESCOP
```
"""
function Base.get(hdus::AbstractVector{<:HDU}, j::Integer, key::AbstractString, default)
	cards = hdus[j].cards
	haskey(cards, key) && return cards[key]
	primary = inheritedcards(hdus, j, key)
	isnothing(primary) ? default : get(primary, key, default)
end

function Base.haskey(hdus::AbstractVector{<:HDU}, j::Integer, key::AbstractString)::Bool
	haskey(hdus[j].cards, key) && return true
	primary = inheritedcards(hdus, j, key)
	!isnothing(primary) && haskey(primary, key)
end

function Base.getindex(hdus::AbstractVector{<:HDU}, j::Integer, key::AbstractString)
	haskey(hdus, j, key) || throw(KeyError(key))
	get(hdus, j, key, nothing)
end

function Base.findfirst(key::AbstractString, hdus::AbstractVector{<:HDU})::Union{Integer, Nothing}
	for (j, hdu) in enumerate(hdus)
		if uppercase(rstrip(hdu.cards[key])) == uppercase(key)
			return j
		end
	end
	nothing
end
