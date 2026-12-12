####    Files that are compressed as a whole, and files that are remote

#  The two bytes that begin a file that is made by compress (`image.fits.Z`)
const COMPRESSMAGIC = UInt8[0x1f, 0x9d]

#  The bytes that begin a file that bzip2 makes (`image.fits.bz2`), that xz makes (`image.fits.xz`), and a zip file (`image.zip`)
const BZIP2MAGIC = UInt8[0x42, 0x5a, 0x68]
const XZMAGIC = UInt8[0xfd, 0x37, 0x7a, 0x58, 0x5a, 0x00]
const ZIPMAGIC = UInt8[0x50, 0x4b, 0x03, 0x04]

#  The magic bytes of the compressions of a whole file, by the kind, which are checked in this order
const WHOLEMAGIC = [:gzip => GZIPMAGIC, :compress => COMPRESSMAGIC, :bzip2 => BZIP2MAGIC, :xz => XZMAGIC, :zip => ZIPMAGIC]

#  How a file is compressed as a whole, from its first bytes, and from its position: :gzip (see `gunzip`), :compress (see `uncompress`), :bzip2, :xz, :zip, or nothing.
#  The position is not changed.
function wholecompression(io::Union{IOStream, IOBuffer})
    pos = position(io)
    magic = read(io, 6)
    seek(io, pos)
    for (kind, bytes) in WHOLEMAGIC
        length(magic) >= length(bytes) && view(magic, 1:length(bytes)) == bytes && return kind
    end
    nothing
end

#  The functions that uncompress the bytes of a file that is compressed with bzip2, xz, or zip (`:bzip2`, `:xz`, and `:zip`), which the extensions of the packages that do it add when the packages are
#  loaded (the extensions `CodecBzip2Ext`, `CodecXzExt`, and `ZipArchivesExt` in `ext`)
const DECOMPRESSORS = Dict{Symbol, Function}()
const DECOMPRESSORPACKAGES = Dict(:bzip2 => "CodecBzip2", :xz => "CodecXz", :zip => "ZipArchives")

#  The state of the codes of a file that compress makes that are read: the codes are read in blocks of 8, which are `nbits` bytes, and the rest of a block that is left when the number of
#  bits changes, or the table is cleared, is not used
mutable struct CompressCodes
    bytes::Vector{UInt8}
    maxbits::Int
    maxmaxcode::Int
    nbits::Int
    maxcode::Int
    freeent::Int
    clear::Bool
    next::Int
    start::Int
    nbytes::Int
    k::Int
end

#  The next code, or -1 at the end of the file
function nextcode!(r::CompressCodes)
    while true
        if r.clear || r.k >= 8 || r.freeent > r.maxcode || (r.k + 1) * r.nbits > 8 * r.nbytes
            if r.freeent > r.maxcode
                r.nbits += 1
                r.maxcode = r.nbits == r.maxbits ? r.maxmaxcode : (1 << r.nbits) - 1
            end
            if r.clear
                r.nbits, r.maxcode, r.clear = 9, (1 << 9) - 1, false
            end
            r.start = r.next
            r.nbytes = min(r.nbits, length(r.bytes) - r.start + 1)
            r.nbytes <= 0 && return -1
            r.next = r.start + r.nbits
            r.k = 0
            (r.k + 1) * r.nbits > 8 * r.nbytes && return -1
        end
        #  the code is `nbits` bits, least significant first, at the bit `k * nbits` of the block
        bit = r.k * r.nbits
        lo, hi = r.start + bit >> 3, r.start + (bit + r.nbits - 1) >> 3
        word = 0
        for j in lo:hi
            word |= Int(r.bytes[j]) << (8 * (j - lo))
        end
        r.k += 1
        return (word >> (bit & 7)) & ((1 << r.nbits) - 1)
    end
end

"""
    uncompress(bytes::AbstractVector{UInt8}) -> Vector{UInt8}

The bytes of the file `bytes` that is made by `compress` (`.Z`, an adaptive Lempel-Ziv-Welch code), e.g., of `image.fits.Z`, uncompressed. The file begins with the bytes
`1f 9d` and a byte that has the largest number of bits of a code (9 to 16) and, if its highest bit is set, that the table of codes is cleared by the code 256. It
is an `ArgumentError` if the file is not one that `compress` makes or is corrupt, e.g., a code that is not in the table.
"""
function uncompress(bytes::AbstractVector{UInt8})
    (length(bytes) >= 3 && bytes[1] == 0x1f && bytes[2] == 0x9d) ||
        throw(ArgumentError("The bytes are not a file that compress makes, which begins with the bytes 1f 9d."))
    flags = bytes[3]
    maxbits, block = Int(flags & 0x1f), flags & 0x80 != 0
    (9 <= maxbits <= 16 && flags & 0x60 == 0) ||
        throw(ArgumentError("The file that compress made has the flags $(repr(flags)), whose number of bits is not 9 to 16, or which has bits that are not defined."))
    maxmaxcode = 1 << maxbits
    prefix = zeros(UInt16, maxmaxcode)
    suffix = UInt8[c < 256 ? c : 0x00 for c in 0:maxmaxcode - 1]
    stack = Vector{UInt8}(undef, maxmaxcode)
    out = Vector{UInt8}(undef, max(3 * length(bytes), 1 << 16))
    count = 0
    codes = CompressCodes(bytes isa Vector{UInt8} ? bytes : Vector{UInt8}(bytes), maxbits, maxmaxcode, 9, (1 << 9) - 1, block ? 257 : 256, false, 4, 4, 0, 8)

    oldcode = nextcode!(codes)
    oldcode == -1 && return UInt8[]
    oldcode < 256 || throw(ArgumentError("The file that compress made is corrupt: its first code, $oldcode, is not a byte."))
    finchar = UInt8(oldcode)
    out[count += 1] = finchar
    while (code = nextcode!(codes)) != -1
        if code == 256 && block
            codes.clear = true
            codes.freeent = 256
            (code = nextcode!(codes)) == -1 && break
        end
        freeent = codes.freeent
        incode = code
        n = 0
        if code >= freeent
            code > freeent && throw(ArgumentError("The file that compress made is corrupt: the code $code is not in its table of $freeent codes."))
            stack[n += 1] = finchar
            code = oldcode
        end
        while code >= 256
            stack[n += 1] = suffix[code + 1]
            code = Int(prefix[code + 1])
        end
        finchar = suffix[code + 1]
        stack[n += 1] = finchar
        count + n > length(out) && resize!(out, max(2 * length(out), count + n))
        @inbounds for j in n:-1:1
            out[count += 1] = stack[j]
        end
        if freeent < maxmaxcode
            prefix[freeent + 1] = oldcode
            suffix[freeent + 1] = finchar
            codes.freeent = freeent + 1
        end
        oldcode = incode
    end
    resize!(out, count)
end

#  The bytes of a file that is compressed as a whole, uncompressed, which `fits` reads from memory. It is an `ArgumentError` if the package that uncompresses the file has not been loaded.
function wholefile(io::IO, kind::Symbol)
    kind === :gzip && return gunzip(read(io))
    kind === :compress && return uncompress(read(io))
    package = DECOMPRESSORPACKAGES[kind]
    haskey(DECOMPRESSORS, kind) || throw(ArgumentError("The file is compressed with $kind, which FITSFiles reads when the package $package is loaded: `using $package`."))
    try
        DECOMPRESSORS[kind](read(io))
    catch err
        err isa ArgumentError && rethrow()
        throw(ArgumentError("The $kind file could not be uncompressed: " * sprint(showerror, err)))
    end
end

#  Is the file a remote file, i.e., a URL of a scheme that `Downloads` reads?
isurl(file::AbstractString) = occursin(r"^(https?|ftp|file)://"i, file)

#  The file that the URL is downloaded to, which is a temporary file that is removed when Julia exits, so that the data of its HDUs, which are read from it when they are accessed, are
#  there as long as the program is. It is an `ArgumentError` if the file cannot be downloaded.
function downloadfile(url::AbstractString; downloader::Union{Downloads.Downloader, Nothing} = nothing)
    path = tempname()
    try
        Downloads.download(url, path; downloader)
    catch err
        rm(path; force = true)
        throw(ArgumentError("The file $url could not be downloaded: " * sprint(showerror, err)))
    end
    path
end
