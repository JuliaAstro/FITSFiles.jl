module CodecXzExt

#  A file that is compressed with xz (`image.fits.xz`) is uncompressed when it is read, which is added to `fits` when CodecXz is loaded (see `FITSFiles.wholefile`).

using FITSFiles: FITSFiles
using CodecXz: XzCompressor, XzDecompressor, transcode
using PrecompileTools: @setup_workload, @compile_workload

function __init__()
    FITSFiles.DECOMPRESSORS[:xz] = bytes -> transcode(XzDecompressor, bytes)
end

#  The reads of files are compiled with this package loaded (see `FITSFiles.wholeworkload`)
@setup_workload begin
    @compile_workload begin
        __init__()
        FITSFiles.wholeworkload(bytes -> transcode(XzCompressor, bytes), "file.fits.xz")
    end
end

end
