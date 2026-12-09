module CodecBzip2Ext

#  A file that is compressed with bzip2 (`image.fits.bz2`) is uncompressed when it is read, which is added to `fits` when CodecBzip2 is loaded (see `FITSFiles.wholefile`).
#  A file of several bzip2 streams is the bytes of all of them.

using FITSFiles: FITSFiles
using CodecBzip2: Bzip2Decompressor, transcode

function __init__()
    FITSFiles.DECOMPRESSORS[:bzip2] = bytes -> transcode(Bzip2Decompressor, bytes)
end

end
