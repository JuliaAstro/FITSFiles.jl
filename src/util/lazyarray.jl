####    LazyArray    ####

"""
	LazyArray(origin, mtime, begpos, format, fields, keywds)

The lazy array file descriptor of the data of an HDU, which is read from the file when the data is
accessed. It is the place of the data of an HDU that a file is scanned for, so that the HDUs of the file are read
without reading their data, which `origin` is the absolute path of, and `mtime` is the modification time of when the HDU was read.
The data are read from the file, or are copied as they are when the HDU is written, only if the file has not changed (see
[`verifylazy`](@ref)). The data that are read, the first time that `hdu.data` is accessed, are kept in `cache`, so that the array that is accessed
again is the same array, whose changes are the data that are written (see [`changeddata`](@ref)).

The `origin` is the bytes of the data and their fill, and not a path, for a compressed HDU whose data are read at once (see `recompressed`).
"""
struct LazyArray{S <: Union{String, Vector{UInt8}}}
	"The path of the file, or the bytes"
	origin::S
	"Modification time"
	mtime::Float64
	"Beginning file position"
	begpos::Int64
	"Array format"
	format::DataFormat
	"Field formats"
	fields::Union{AbstractField, AbstractVector{<:AbstractField}}
	"HDU keywords"
	keywds::NamedTuple
	"The data that were read, or `nothing` if they are not"
	cache::Base.RefValue{Any}
end

LazyArray(origin, mtime, begpos, format, fields, keywds) = LazyArray(origin, Float64(mtime), Int64(begpos), format, fields, keywds, Ref{Any}(nothing))

"""
	verifylazy(data::LazyArray)

Return the lazy array `data` of the data of an HDU, or raise an `ArgumentError` if the file that the data are read from does not exist, or
has been modified since the HDU was read, since the position and the size of the data that the header says are not those of the file then.
"""
function verifylazy(data::LazyArray{String})
	isfile(data.origin) || throw(ArgumentError("The file $(data.origin), which the data of the HDU are read from, does not exist."))
	stat(data.origin).mtime == data.mtime || throw(ArgumentError("The file $(data.origin), which the data of the HDU are read from, " *
		"has been modified since the HDU was read, so the data are not those that the header describes."))
	data
end

#  (bytes that are in memory are not changed by another program)
verifylazy(data::LazyArray{Vector{UInt8}}) = data

#  The file of the lazy array that is open at the first byte of the data, which `verifylazy` verifies, or its bytes
function openlazy(data::LazyArray{String})
	verifylazy(data)
	io = open(data.origin)
	seek(io, data.begpos)
	io
end
openlazy(data::LazyArray{Vector{UInt8}}) = IOBuffer(data.origin)

#  Copy `n` bytes from `src` to `dst`, a chunk at a time, so that the data of any size are not in memory at once
function copybytes(dst::IO, src::IO, n::Integer; chunk::Integer = 1 << 23)
	buffer = Vector{UInt8}(undef, min(n, chunk))
	while n > 0
		m = min(n, length(buffer))
		readbytes!(src, buffer, m) == m || throw(ArgumentError("The file has fewer bytes than the header of the HDU says."))
		write(dst, view(buffer, 1:m))
		n -= m
	end
	nothing
end
