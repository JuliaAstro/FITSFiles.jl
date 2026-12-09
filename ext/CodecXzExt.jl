module CodecXzExt

#  A file that is compressed with xz (`image.fits.xz`) is uncompressed when it is read, which is added to `fits` when CodecXz is loaded (see `FITSFiles.wholefile`).

using FITSFiles: FITSFiles
using CodecXz: XzDecompressor, transcode

function __init__()
    FITSFiles.DECOMPRESSORS[:xz] = bytes -> transcode(XzDecompressor, bytes)
end

end
