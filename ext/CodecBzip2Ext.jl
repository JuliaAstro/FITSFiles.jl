module CodecBzip2Ext

#  A file that is compressed with bzip2 (`image.fits.bz2`) is uncompressed when it is read, which is added to `fits` when CodecBzip2 is loaded (see `FITSFiles.wholefile`).
#  A file of several bzip2 streams is the bytes of all of them.

using FITSFiles: FITSFiles
using CodecBzip2: Bzip2Compressor, Bzip2Decompressor, transcode
using PrecompileTools: @setup_workload, @compile_workload

function __init__()
    FITSFiles.DECOMPRESSORS[:bzip2] = bytes -> transcode(Bzip2Decompressor, bytes)
end

#  The decompression of a file is compiled (the reads of files are compiled with TranscodingStreams, which this package loads, by the extension `TranscodingStreamsExt`)
@setup_workload begin
    @compile_workload begin
        __init__()
        FITSFiles.codecworkload(bytes -> transcode(Bzip2Compressor, bytes), "file.fits.bz2")
    end
end

end
