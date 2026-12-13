module TranscodingStreamsExt

#  TranscodingStreams, which CodecZlib, CodecBzip2, CodecXz, and other packages load, adds methods of `mark`, `reset`, and `show` that change the code that the read of every file calls, so
#  that it is compiled again the first time, which takes about 0.4 s. The reads of files are compiled with it loaded here (see `FITSFiles.wholeworkload`), so that the compiled code is the
#  extension's, which is loaded with it, whatever loaded it.

using FITSFiles: FITSFiles, Gzip, encode
using TranscodingStreams: TranscodingStreams
using PrecompileTools: @setup_workload, @compile_workload

@setup_workload begin
    @compile_workload begin
        FITSFiles.wholeworkload(bytes -> encode(Gzip{UInt8}(), bytes), "file.fits.gz")
    end
end

end
