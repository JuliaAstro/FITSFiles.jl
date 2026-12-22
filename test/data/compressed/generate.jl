#  Makes the compressed images that the tests of ZImage read (test/zimage_tests.jl) with the cfitsio library, whose own decompression of each is the expected image, which is
#  written as an uncompressed file, NAME.expected.fits, beside the compressed file, NAME.fits. The files are not made when the tests run: they are in this directory.
#  Run it in an environment that has the CFITSIO package: julia --project=<that environment> generate.jl <this directory>
using CFITSIO
const LIB = CFITSIO.libcfitsio
const RICE_1, GZIP_1, GZIP_2, PLIO_1, HCOMPRESS_1, NOCOMPRESS = 11, 21, 22, 31, 41, -1
const NO_DITHER, SUBTRACTIVE_DITHER_1, SUBTRACTIVE_DITHER_2 = -1, 1, 2
function check(s, what)
    s[] == 0 || error("$what failed with status $(s[])")
end
function write_compressed(path, image; comptype, tile = nothing, quantize = nothing, method = nothing, scale = nothing, smooth = nothing, seed = nothing, keywords = ())
    f = CFITSIO.fits_create_file("!" * path)
    s = Ref{Cint}(0)
    ccall((:fits_set_compression_type, LIB), Cint, (Ptr{Cvoid}, Cint, Ptr{Cint}), f.ptr, comptype, s); check(s, "type")
    if !isnothing(tile)
        t = Clong[tile...]
        ccall((:fits_set_tile_dim, LIB), Cint, (Ptr{Cvoid}, Cint, Ptr{Clong}, Ptr{Cint}), f.ptr, length(t), t, s); check(s, "tile")
    end
    isnothing(quantize) || (ccall((:fits_set_quantize_level, LIB), Cint, (Ptr{Cvoid}, Cfloat, Ptr{Cint}), f.ptr, quantize, s); check(s, "q"))
    isnothing(method) || (ccall((:fits_set_quantize_method, LIB), Cint, (Ptr{Cvoid}, Cint, Ptr{Cint}), f.ptr, method, s); check(s, "m"))
    isnothing(scale) || (ccall((:fits_set_hcomp_scale, LIB), Cint, (Ptr{Cvoid}, Cfloat, Ptr{Cint}), f.ptr, scale, s); check(s, "hs"))
    isnothing(smooth) || (ccall((:fits_set_hcomp_smooth, LIB), Cint, (Ptr{Cvoid}, Cint, Ptr{Cint}), f.ptr, smooth, s); check(s, "hm"))
    CFITSIO.fits_create_img(f, eltype(image), collect(size(image)))
    for (key, value) in keywords
        CFITSIO.fits_write_key(f, key, value, "")
    end
    if any(isnan, image) && quantize != 0
        #  (the NaN are the undefined pixels, which cfitsio quantizes as ZBLANK if it is told which value they have)
        flagged = copy(image); flagged[isnan.(image)] .= NULLFLAG
        CFITSIO.fits_write_pixnull(f, ones(Int, ndims(image)), length(image), vec(flagged), eltype(image)(NULLFLAG))
    else
        CFITSIO.fits_write_pix(f, ones(Int, ndims(image)), length(image), vec(image))
    end
    CFITSIO.fits_close_file(f)
end
const NULLFLAG = -9999.5
function read_expected(path, T, dims)
    f = CFITSIO.fits_open_file(path)
    CFITSIO.fits_movabs_hdu(f, 2)
    a = zeros(T, dims...)
    CFITSIO.fits_read_pix(f, ones(Int, length(dims)), length(a), T <: AbstractFloat ? T(NaN) : zero(T), a)
    CFITSIO.fits_close_file(f)
    a
end
function write_plain(path, image)
    f = CFITSIO.fits_create_file("!" * path)
    CFITSIO.fits_create_img(f, eltype(image), collect(size(image)))
    CFITSIO.fits_write_pix(f, ones(Int, ndims(image)), length(image), vec(image))
    CFITSIO.fits_close_file(f)
end
dir = isempty(ARGS) ? joinpath(@__DIR__, "fixtures") : ARGS[1]
mkpath(dir)
smooth(T, n1, n2) = T[round(Int, 100 + 30sin(i / 4) * cos(j / 3)) for i in 1:n1, j in 1:n2]
#  an integer image with a noise of a few counts, whose scale of the noise (a positive SCALE) is not 0
noisy(T, n1, n2) = T[round(Int, 100 + 30sin(i / 4) * cos(j / 3) + 6sin(7i + 5j + 3i * j) + 3cos(11i - 13j)) for i in 1:n1, j in 1:n2]
noise(n1, n2, n3 = 1) = Float32[200 + 10sin(i / 5) * cos(j / 4) + 3sin(7i + 5j + 11k) for i in 1:n1, j in 1:n2, k in 1:n3]
cases = [
    "rice_int16" => (smooth(Int16, 20, 10), (comptype = RICE_1, tile = (10, 2))),
    "rice_uint8" => (UInt8.(clamp.(smooth(Int16, 17, 9), 0, 255)), (comptype = RICE_1,)),
    "rice_int32_3d" => (Int32[round(Int, 1000 + 10i - 3j + 50k) for i in 1:12, j in 1:8, k in 1:3], (comptype = RICE_1, tile = (6, 4, 1))),
    "gzip1_int32" => (smooth(Int32, 15, 11), (comptype = GZIP_1, tile = (15, 4))),
    "gzip2_int16" => (smooth(Int16, 15, 11), (comptype = GZIP_2, tile = (8, 8))),
    "gzip1_float32" => (noise(14, 9), (comptype = GZIP_1, tile = (14, 3))),
    "gzip2_float64" => (Float64.(noise(13, 7)), (comptype = GZIP_2,)),
    "plio_int16" => (Int16[(i + 2j) % 7 == 0 ? 5 : (i > 12 ? 2 : 0) for i in 1:24, j in 1:10], (comptype = PLIO_1, tile = (24, 2))),
    #  (the unsigned 16-bit integers that are all of the range, which cfitsio shifts by 32768 for PLIO)
    "plio_uint16" => (UInt16[mod((i * 7919 + j * 104729) * (i + j), 65536) * (mod(i + 2j, 3) == 0) for i in 1:40, j in 1:12], (comptype = PLIO_1, tile = (40, 3))),
    "hcompress_int32" => (smooth(Int32, 32, 24), (comptype = HCOMPRESS_1, tile = (32, 24), scale = 0.0f0)),
    "hcompress_int16_lossy" => (smooth(Int16, 32, 32), (comptype = HCOMPRESS_1, tile = (16, 16), scale = 2.0f0)),
    "hcompress_odd_lossy" => (smooth(Int32, 33, 21), (comptype = HCOMPRESS_1, tile = (11, 7), scale = 3.0f0)),
    "hcompress_smooth" => (smooth(Int16, 32, 32), (comptype = HCOMPRESS_1, tile = (16, 16), scale = 4.0f0, smooth = 1)),
    "hcompress_odd_smooth" => (smooth(Int32, 37, 29), (comptype = HCOMPRESS_1, tile = (19, 15), scale = 6.0f0, smooth = 1)),
    "hcompress_noise_rel" => (noisy(Int16, 40, 30), (comptype = HCOMPRESS_1, tile = (20, 15), scale = 1.5f0)),
    "hcompress_noise_odd" => (noisy(Int32, 33, 21), (comptype = HCOMPRESS_1, tile = (11, 7), scale = 0.5f0)),
    "hcompress_noise_abs" => (noisy(Int16, 40, 30), (comptype = HCOMPRESS_1, tile = (20, 15), scale = -6.0f0)),
    "hcompress_float32" => (noise(30, 20), (comptype = HCOMPRESS_1, tile = (30, 10), quantize = 4.0f0, method = SUBTRACTIVE_DITHER_1)),
    "rice_float32_dither1" => (noise(30, 20), (comptype = RICE_1, tile = (30, 5), quantize = 4.0f0, method = SUBTRACTIVE_DITHER_1)),
    "rice_float32_nodither" => (noise(30, 20), (comptype = RICE_1, tile = (30, 5), quantize = 4.0f0, method = NO_DITHER)),
    "rice_float32_dither2" => (map(x -> x > 205 ? 0.0f0 : x, noise(30, 20)), (comptype = RICE_1, tile = (30, 5), quantize = 4.0f0, method = SUBTRACTIVE_DITHER_2)),
    "rice_float64_dither1" => (Float64.(noise(16, 12)), (comptype = RICE_1, tile = (16, 4), quantize = 8.0f0, method = SUBTRACTIVE_DITHER_1)),
    "rice_int16_blank" => (Int16[(i + j) % 11 == 0 ? -32768 : round(Int, 100 + 20i - j) for i in 1:16, j in 1:8], (comptype = RICE_1, tile = (16, 2), keywords = ["BLANK" => -32768])),
]
let nan = NaN32
    img = noise(30, 20); img[3, 3] = nan; img[10, 7] = nan; img[1, 20] = nan
    push!(cases, "rice_float32_nan" => (img, (comptype = RICE_1, tile = (30, 5), quantize = 4.0f0, method = SUBTRACTIVE_DITHER_1)))
end
#  floating-point images that have undefined pixels (NaN), zeros, rows of fewer than 9 pixels, tiles of 3 dimensions, and a range that is too wide, whose quantization is the one of cfitsio
let nan = NaN32
    img = noise(30, 20); img[3, 3] = nan; img[10, 7] = nan; img[1, 20] = nan; img[:, 16] .= nan
    push!(cases, "rice_float32_null" => (img, (comptype = RICE_1, tile = (30, 5), quantize = 4.0f0, method = SUBTRACTIVE_DITHER_1)))
    push!(cases, "rice_float32_null_nodither" => (img, (comptype = RICE_1, tile = (30, 5), quantize = 2.0f0, method = NO_DITHER)))
    zeros_ = map(x -> x > 205 ? 0.0f0 : x, img)
    push!(cases, "rice_float32_null_dither2" => (zeros_, (comptype = RICE_1, tile = (15, 5), quantize = 4.0f0, method = SUBTRACTIVE_DITHER_2)))
    push!(cases, "rice_float64_null" => (Float64.(img), (comptype = RICE_1, tile = (10, 4), quantize = 8.0f0, method = SUBTRACTIVE_DITHER_1)))
end
push!(cases, "rice_float32_3d" => (noise(12, 10, 6), (comptype = RICE_1, tile = (12, 5, 2), quantize = 4.0f0, method = SUBTRACTIVE_DITHER_1)))
push!(cases, "rice_float32_short_rows" => (noise(20, 12), (comptype = RICE_1, tile = (4, 3), quantize = 4.0f0, method = SUBTRACTIVE_DITHER_1)))
push!(cases, "rice_float32_tiny_tiles" => (noise(20, 12), (comptype = RICE_1, tile = (3, 2), quantize = 4.0f0, method = SUBTRACTIVE_DITHER_1)))
let img = noise(30, 20)
    img[5, 3] = 8f8       #  a range of 3e9 scales, which is centered
    img[7, 12] = 3f13     #  a range that is more than 2^32 scales, which is not quantized
    push!(cases, "rice_float32_range" => (img, (comptype = RICE_1, tile = (30, 5), quantize = 4.0f0, method = NO_DITHER)))
end
#  H-compress of integers that are near the limits of 32 bits (cfitsio has a transform of 64 bits for 32-bit integers, and for the quantized values of floating-point images), and of quantized values with
#  undefined pixels, whose integers are near the integer of the undefined pixels
big(A) = Int32[round(Int, A * sin(i / 5) * cos(j / 4) + 40sin(7i + 5j + 3i * j)) for i in 1:48, j in 1:32]
push!(cases, "hcompress_int32_big" => (big(2^31 - 5000), (comptype = HCOMPRESS_1, tile = (48, 32), scale = 0.0f0)))
push!(cases, "hcompress_int32_big_lossy" => (big(2^31 - 5000), (comptype = HCOMPRESS_1, tile = (24, 16), scale = -1000.0f0)))
let img = noise(30, 20); img[3, 3] = NaN32; img[10, 7] = NaN32; img[1, 20] = NaN32; img[:, 16] .= NaN32
    push!(cases, "hcompress_float32_null" => (img, (comptype = HCOMPRESS_1, tile = (30, 10), quantize = 4.0f0, method = SUBTRACTIVE_DITHER_1, scale = 0.0f0)))
    push!(cases, "hcompress_float64_null_nodither" => (Float64.(img), (comptype = HCOMPRESS_1, tile = (30, 10), quantize = 8.0f0, method = NO_DITHER, scale = 0.0f0)))
end
#  A negative quantization level is an absolute scale: the step of the quantized values is its absolute value, whatever the noise. The images have a tile of undefined pixels, a tile with some, and a tile
#  whose range is too wide for the step, which is not quantized
let img = noise(30, 20); img[:, 1:5] .= NaN32; img[3, 8] = NaN32; img[7, 12] = 3f9
    push!(cases, "rice_float32_absolute" => (img, (comptype = RICE_1, tile = (30, 5), quantize = -0.25f0, method = SUBTRACTIVE_DITHER_1)))
    push!(cases, "hcompress_float64_absolute" => (Float64.(img), (comptype = HCOMPRESS_1, tile = (30, 5), quantize = -0.01f0, method = NO_DITHER, scale = 0.0f0)))
end
#  A tile with an infinite pixel is not quantized, whatever its scale (an absolute one here): the tiles of all +Inf, of -Inf and +Inf, of one Inf, and of none, which cfitsio stores by gzip of level 1
let img = noise(20, 20); img[:, 1:5] .= Inf32; img[1, 6] = -Inf32; img[2, 6] = Inf32; img[4, 12] = Inf32
    push!(cases, "rice_float32_inf" => (img, (comptype = RICE_1, tile = (20, 5), quantize = -0.5f0, method = SUBTRACTIVE_DITHER_1)))
end
#  Floating-point images that are not quantized (a level of 0), which cfitsio compresses without loss and says so in ZQUANTIZ = 'NONE': a tile of numbers that have a noise, one with NaN and infinite pixels, and
#  one of zeros
let img = noise(16, 12); img[3, 6] = NaN32; img[10, 7] = Inf32; img[11, 7] = -Inf32; img[:, 9:12] .= 0
    push!(cases, "gzip1_float32_lossless" => (img, (comptype = GZIP_1, tile = (16, 4), quantize = 0.0f0)))
    push!(cases, "gzip2_float64_lossless" => (Float64.(img), (comptype = GZIP_2, tile = (16, 4), quantize = 0.0f0)))
end
for (name, (image, options)) in cases
    path = joinpath(dir, name * ".fits")
    try
        write_compressed(path, image; options...)
        expected = read_expected(path, eltype(image), size(image))
        write_plain(joinpath(dir, name * ".expected.fits"), expected)
        println(rpad(name, 28), filesize(path), " bytes, expected == original: ", expected == image)
    catch e
        println(rpad(name, 28), "FAILED: ", sprint(showerror, e)[1:min(end, 150)])
    end
end
