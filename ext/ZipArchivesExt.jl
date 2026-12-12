module ZipArchivesExt

#  A zip file (`image.zip`) is uncompressed when it is read, which is added to `fits` when ZipArchives is loaded (see `FITSFiles.wholefile`). A zip file can hold several files,
#  so the file that is read is the only one that is not a directory, or the only one that has a FITS name (`.fits`, `.fit`, or `.fts`, and `.gz`, `.Z`, `.bz2`, or `.xz`
#  after it), and it is an `ArgumentError` if there is not one.

using FITSFiles: FITSFiles
using ZipArchives: ZipReader, ZipWriter, zip_names, zip_isdir, zip_readentry, zip_writefile
using PrecompileTools: @setup_workload, @compile_workload

const FITSNAME = r"\.(fits?|fts)(\.(gz|Z|bz2|xz))?$"i

function unzip(bytes::AbstractVector{UInt8})
    reader = ZipReader(bytes)
    names = zip_names(reader)
    files = [j for j in eachindex(names) if !zip_isdir(reader, j)]
    length(files) > 1 && (files = [j for j in files if occursin(FITSNAME, names[j])])
    length(files) == 1 || throw(ArgumentError("The zip file has $(length(names)) entries, $(isempty(files) ? "none of which is" : "more than one of which is") " *
        "a file with a FITS name (.fits, .fit, or .fts), so the file to read is not known: " * join(names, ", ") * "."))
    zip_readentry(reader, only(files))
end

function __init__()
    FITSFiles.DECOMPRESSORS[:zip] = unzip
end

#  A zip file that holds the bytes of a file
function zipfile(bytes::Vector{UInt8})
    io = IOBuffer()
    ZipWriter(io) do writer
        zip_writefile(writer, "file.fits", bytes)
    end
    take!(io)
end

#  The decompression of a file is compiled (the reads of files are compiled with TranscodingStreams, which this package loads, by the extension `TranscodingStreamsExt`)
@setup_workload begin
    @compile_workload begin
        __init__()
        FITSFiles.codecworkload(zipfile, "file.zip")
    end
end

end
