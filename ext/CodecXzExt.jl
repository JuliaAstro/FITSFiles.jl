module CodecXzExt

#  A file that is compressed with xz (`image.fits.xz`) is uncompressed when it is read, which is added to `fits` when CodecXz is loaded (see `FITSFiles.wholefile`).

using FITSFiles: FITSFiles
using CodecXz: XzCompressor, XzDecompressor, transcode
using PrecompileTools: @setup_workload, @compile_workload

function __init__()
    FITSFiles.DECOMPRESSORS[:xz] = bytes -> transcode(XzDecompressor, bytes)
end

#  The decompression of a file is compiled (the reads of files are compiled with TranscodingStreams, which this package loads, by the extension `TranscodingStreamsExt`)
@setup_workload begin
    @compile_workload begin
        __init__()
        FITSFiles.codecworkload(bytes -> transcode(XzCompressor, bytes), "file.fits.xz")
    end
end

end
