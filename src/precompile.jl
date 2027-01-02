####    The code that is compiled when the package is, so that it is not when the data of the first HDU are read or written

using PrecompileTools: @setup_workload, @compile_workload

#  Random groups of each type of BITPIX, as columns and as records, whose values are the stored values, are scaled, or have undefined values, are written,
#  and are read as columns, as records, and with the stored values only, from memory and from a file, which maps the data. The data that are read and then
#  changed are written again
@setup_workload begin
    groups, shape = 4, (3, 2)
    array(T) = reshape(T[1:groups*prod(shape);], groups, shape...)
    columns(T, params = 2) = NamedTuple{(:UU, :DATE, :data)[[1:params-1; 3]]}((T[1:groups;], [T[1:groups;] for _ in 2:params-1]..., array(T)))
    records(T) = [(UU = T(g), DATE = T(g), data = T[g * i for i in 1:3, j in 1:2]) for g in 1:groups]
    scales = Card{<:Any}[Card("PSCAL1", 2.0), Card("PZERO1", 1.0), Card("BSCALE", 2.0), Card("BZERO", 3.0)]
    blanks = Card{<:Any}[Card("BLANK", -1), Card("BSCALE", 0.5), Card("BZERO", 3.0), Card("PSCAL1", 0.25), Card("PZERO1", 2.0)]
    offsets = Card{<:Any}[Card("PZERO1", 32768), Card("PZERO2", 32768), Card("BZERO", 32768)]
    integers = (UU = Int16[1:groups;], DATE = Int16[1:groups;], data = replace(array(Int16), 7 => Int16(-1)))
    @compile_workload begin
        #  the HDUs that are read, whose columns have the types of the stored values and of the physical values, the first three of which are also read
        #  from a file
        hdus = [HDU(Random, columns(Float32, 3)), HDU(Random, columns(Float32, 3), scales), HDU(Random, integers, blanks),
            HDU(Random, columns(Int16, 3), blanks[2:3]), HDU(Random, columns(UInt16, 3), offsets)]
        append!(hdus, HDU(Random, columns(T, 2)) for T in (UInt8, Int16, Int32, Int64, Float64))
        append!(hdus, (HDU(Random, records(Float32)), HDU(Random, records(Float32), scales[[1, 3, 4]]), HDU(Random, records(Int16), blanks[1:1]),
            HDU(Random, (UU = Float32[1:groups;] .+ [0f0 1f0], data = array(Float32)))))
        for (j, hdu) in enumerate(hdus)
            io = IOBuffer()
            write(io, [hdu])
            write(IOBuffer(), [hdu]; strict = false)
            #  and to a file, which is another type of stream
            mktempdir() do dir
                write(joinpath(dir, "groups.fits"), [hdu])
            end
            #  and the data that are changed after they are read are written, which has them encoded again
            for kwds in ((;), (; record = true))
                read1 = fits(seekstart(io); kwds...)[1]
                data = read1.data
                values = data isa NamedTuple ? data.data : data
                values isa AbstractArray ? (values[1] = values[2]) : nothing
                write(IOBuffer(), [read1])
                j <= 3 || break
            end
            j <= 3 || continue
            for kwds in ((;), (; record = true), (; scale = false))
                fits(seekstart(io); kwds...)[1].data
            end
            #  and read from a file, whose data are read when they are asked for, or are mapped, and are copied
            mktempdir() do dir
                path = joinpath(dir, "groups.fits")
                write(path, [hdu])
                fits(path)[1].data
                map(collect, fits(path; access = :mapped)[1].data)
            end
        end
    end
end

#  Tables are written, and are read as columns, as records, and with the stored values only, from memory and from a file, whose binary tables map the
#  data. The columns have each type of number, and are scaled, have undefined values, strings, logical values, bits, complex numbers, arrays and
#  variable-length arrays
@setup_workload begin
    rows = 4
    cards(args...) = Card{<:Any}[Card(key, value) for (key, value) in args]
    numbers(T) = (a = T[1:rows;], b = T[rows:-1:1;])
    binaries = [HDU(Bintable, numbers(T)) for T in (Int16, Int32, Int64, UInt8, Float32, Float64)]
    append!(binaries, (HDU(Bintable, (a = Int32[1:rows;], b = Float64[1:rows;], c = Int16[1:rows;], d = Float32[1:rows;])),
        HDU(Bintable, (a = UInt16[1:rows;], b = UInt32[1:rows;], c = UInt64[1:rows;])),
        HDU(Bintable, (a = Int16[1:rows;], b = Int32[1:rows;]), cards("TSCAL1" => 0.5, "TZERO1" => 1.0, "TSCAL2" => 0.25, "TZERO2" => 2.0)),
        HDU(Bintable, (a = ["row$i" for i in 1:rows], b = ["x$i" for i in 1:rows])),
        HDU(Bintable, (a = isodd.(1:rows), b = iseven.(1:rows))),
        HDU(Bintable, (a = [BitVector(isodd.(1:12)) for _ in 1:rows],)),
        HDU(Bintable, (a = ComplexF32[i + 1im for i in 1:rows], b = ComplexF64[i - 1im for i in 1:rows])),
        HDU(Bintable, (a = [Float32[i j; j i] for i in 1:rows, j in 1:1][:], b = [Int16[i, i + 1, i + 2] for i in 1:rows])),
        HDU(Bintable, (a = [Float64[1:i;] for i in 1:rows], b = [Int32[1:i;] for i in 1:rows])),
        HDU(Bintable, (a = Union{Int32, Missing}[iseven(i) ? missing : i for i in 1:rows], b = Union{Float32, Missing}[iseven(i) ? missing : i for i in 1:rows]),
            cards("TNULL1" => -999))))
    #  (the columns of numbers are read with the other columns, whose types are those of the other columns that the numbers are with)
    append!(binaries, (HDU(Bintable, (a = Int32[1:rows;], b = Float64[1:rows;], c = ["row$i" for i in 1:rows])), HDU(Bintable, (c = ["row$i" for i in 1:rows], a = Int32[1:rows;])),
        HDU(Bintable, (a = Int16[1:rows;], c = ["row$i" for i in 1:rows], b = Float32[1:rows;])), HDU(Bintable, (a = Int32[1:rows;], b = isodd.(1:rows))),
        HDU(Bintable, (a = Int32[1:rows;], b = ComplexF32[i + 1im for i in 1:rows])), HDU(Bintable, (a = Int32[1:rows;], b = [Float64[1:i;] for i in 1:rows])),
        HDU(Bintable, (a = Int32[1:rows;], b = Int16[k * i for i in 1:rows, k in 1:3])), HDU(Bintable, (a = Int32[1:rows;], b = [BitVector(isodd.(1:12)) for _ in 1:rows]))))
    asciis = [HDU(Table, (a = [i for i in 1:rows], b = [2.5i for i in 1:rows], c = ["s$i" for i in 1:rows])), HDU(Table, (a = Int32[1:rows;], b = Float32[1:rows;]))]
    scaleds = binaries[[8, 9, 16]]
    @compile_workload begin
        for hdu in [binaries; asciis]
            hdus = [HDU(Primary), hdu]
            io = IOBuffer()
            write(io, hdus)
            for kwds in ((;), (; record = true), (; scale = false))
                fits(seekstart(io); kwds...)[2].data
                kwds == (; record = true) && !(hdu in scaleds) && break
            end
            mktempdir() do dir
                path = joinpath(dir, "table.fits")
                write(path, hdus)
                fits(path)[2].data
                hdu in asciis || map(collect, fits(path; access = :mapped)[2].data)
            end
        end
    end
end

#  Tile-compressed images are written, and are read, from memory and from a file. The images have each type of number, and are compressed with Rice, gzip (and
#  its shuffle), PLIO, and H-compress, and the floating-point numbers are quantized, with a dither or not, and have undefined values
@setup_workload begin
    nx, ny = 12, 8
    image(T) = T[mod(3i + 5j, 100) + 20 for i in 1:nx, j in 1:ny]
    wavy(T) = T[10sin(i / 3) + 7cos(j / 2) + 50 for i in 1:nx, j in 1:ny]
    undefined(T) = (values = wavy(T); values[3, 2] = values[10, 7] = NaN; values)
    quantized = (; quantize = 4, dither = 1)
    images = [(Rice{Int8}(; npix = 1), image(UInt8), (;)), (Rice{Int16}(; npix = 1), image(Int16), (;)), (Rice{Int32}(; npix = 1), image(Int32), (;)),
        (Rice{Int16}(; npix = 1), image(UInt16), (;)), (Rice{Int32}(; npix = 1), wavy(Float32), quantized), (Rice{Int32}(; npix = 1), wavy(Float64), quantized),
        (Rice{Int32}(; npix = 1), wavy(Float32), (; quantize = 4, dither = 0)), (Rice{Int32}(; npix = 1), undefined(Float32), quantized),
        (Gzip{UInt8}(), image(UInt8), (;)), (Gzip{Int16}(), image(Int16), (;)), (Gzip{Int32}(), image(Int32), (;)), (Gzip{Int64}(), image(Int64), (;)),
        (Gzip{Int16}(), image(UInt16), (;)), (Gzip{Float32}(), wavy(Float32), (;)), (Gzip{Float64}(), wavy(Float64), (;)),
        (Gzip{Int16}(; shuffle = true), image(Int16), (;)), (Gzip{Float32}(; shuffle = true), wavy(Float32), (;)), (Gzip{Int32}(), wavy(Float32), quantized),
        (PLIO(; npix = 1), image(Int16), (;)), (PLIO(; npix = 1), image(Int32), (;)),
        (HCompress(), image(Int16), (;)), (HCompress(), image(Int32), (;)), (HCompress(; scale = 2), image(Int16), (;)), (HCompress(), wavy(Float32), quantized),
        (HCompress(), undefined(Float32), quantized)]
    @compile_workload Logging.with_logger(Logging.NullLogger()) do
        for (compression, data, options) in images
            hdus = [HDU(Primary), HDU(ZImage, data; compression, tile = compression isa HCompress ? (nx, 4) : (nx, 1), options...)]
            io = IOBuffer()
            write(io, hdus)
            fits(seekstart(io))[2].data
            mktempdir() do dir
                path = joinpath(dir, "image.fits")
                write(path, hdus)
                fits(path)[2].data
            end
        end
    end
end

#  Tile-compressed tables are written, and are read as columns and as records, from memory and from a file. The tables have the columns of each type of number, strings, logical values, complex numbers,
#  arrays, and variable-length arrays, which are compressed by each algorithm, in one tile and in tiles of a few rows
@setup_workload begin
    rows = 8
    table = (I = Int16[mod(100i, 3000) for i in 1:rows], J = Int32[1000i + 7 for i in 1:rows], K = Int64[10^10 * i for i in 1:rows], E = Float32[1.5i + sin(i) for i in 1:rows],
        D = Float64[exp(i / 30) for i in 1:rows], A = ["row$i" for i in 1:rows], B = UInt8[i % 7 for i in 1:rows], L = Bool[i % 3 == 0 for i in 1:rows],
        C = ComplexF32[i + 1im * sin(i) for i in 1:rows], M = ComplexF64[i - 1im * cos(i) for i in 1:rows], R = Int32[k * i for i in 1:rows, k in 1:3])
    variable = (V = [Int32[i * k for k in 1:(1 + i % 5)] for i in 1:rows], T = [Vector{UInt8}(codeunits("text of row $i")) for i in 1:rows],
        W = [Float64[k / i for k in 1:(i % 4)] for i in 1:rows], J = Int32[7i for i in 1:rows])
    algorithms = (nothing, "RICE_1", "GZIP_1", "GZIP_2", "NOCOMPRESS")
    #  (cfitsio cannot read NOCOMPRESS, which is warned about)
    ztables = Logging.with_logger(Logging.NullLogger()) do
        vec([HDU(ZTable, data; compression, tilelen = 3) for data in (table, variable), compression in algorithms])
    end
    append!(ztables, (HDU(ZTable, table), HDU(ZTable, variable), HDU(ZTable, (a = ComplexF32[i + 1im for i in 1:rows],)), HDU(ZTable, (a = ComplexF64[i - 1im for i in 1:rows],)),
        HDU(ZTable, [(A = Int32(i), B = "r$i") for i in 1:rows]; tilelen = 3)))
    @compile_workload Logging.with_logger(Logging.NullLogger()) do
        for hdu in ztables
            hdus = [HDU(Primary), hdu]
            io = IOBuffer()
            write(io, hdus)
            for kwds in ((;), (; record = true))
                fits(seekstart(io); kwds...)[2].data
            end
            mktempdir() do dir
                path = joinpath(dir, "ztable.fits")
                write(path, hdus)
                fits(path)[2].data
            end
        end
    end
end

#  The world-coordinate systems of the HDUs are made when they are read, and their transformations are called, from the keywords of each celestial projection, with the coordinate systems of
#  the frames, the matrices, and the distortions of SIP, the spectral axes of each type and algorithm, the time and the linear axes, and the alternative versions
@setup_workload begin
    headercards(pairs...) = Card{<:Any}[Card(key, value) for (key, value) in pairs]
    sky(code; extra = (), lon = "RA--", lat = "DEC-", frame = ("RADESYS" => "ICRS",)) = headercards("CTYPE1" => lon * "-" * code, "CTYPE2" => lat * "-" * code, "CRPIX1" => 3.5, "CRPIX2" => 2.5,
        "CDELT1" => -0.003, "CDELT2" => 0.003, "CRVAL1" => 45.83, "CRVAL2" => 63.57, "CUNIT1" => "deg", "CUNIT2" => "deg", extra..., frame...)
    headers = [sky(code) for code in ("TAN", "SIN", "ARC", "STG", "ZEA", "AIR", "CAR", "MER", "CEA", "SFL", "PAR", "MOL", "AIT", "PCO", "TSC", "CSC", "QSC", "HPX", "XPH")]
    push!(headers, sky("ZPN"; extra = ("PV2_1" => 1.0, "PV2_2" => 0.1, "PV2_3" => 0.01)), sky("AZP"; extra = ("PV2_1" => 2.0, "PV2_2" => 10.0)),
        sky("SZP"; extra = ("PV2_1" => 2.0, "PV2_2" => 10.0, "PV2_3" => 45.0)), sky("CYP"; extra = ("PV2_1" => 3.0, "PV2_2" => 0.8)), sky("BON"; extra = ("PV2_1" => 35.0,)))
    append!(headers, sky(code; extra = ("PV2_1" => 45.0, "PV2_2" => 10.0)) for code in ("COP", "COE", "COD", "COO"))
    push!(headers, sky("TAN"; lon = "GLON", lat = "GLAT", frame = ()), sky("TAN"; lon = "ELON", lat = "ELAT", frame = ()),
        sky("TAN"; frame = ("RADESYS" => "FK5", "EQUINOX" => 2000.0)), sky("TAN"; frame = ("RADESYS" => "FK4", "EQUINOX" => 1950.0)),
        sky("TAN"; extra = ("PC1_1" => 0.9, "PC1_2" => 0.1, "PC2_1" => -0.1, "PC2_2" => 0.9)),
        headercards("CTYPE1" => "RA---TAN", "CTYPE2" => "DEC--TAN", "CRPIX1" => 3.5, "CRPIX2" => 2.5, "CRVAL1" => 45.83, "CRVAL2" => 63.57, "CD1_1" => -0.003, "CD1_2" => 0.0005, "CD2_1" => 0.0004, "CD2_2" => 0.003),
        headercards("CTYPE1" => "RA---TAN-SIP", "CTYPE2" => "DEC--TAN-SIP", "CRPIX1" => 3.5, "CRPIX2" => 2.5, "CDELT1" => -0.003, "CDELT2" => 0.003, "CRVAL1" => 45.83, "CRVAL2" => 63.57,
            "A_ORDER" => 2, "A_2_0" => 3.3e-5, "A_0_2" => 1e-5, "B_ORDER" => 2, "B_0_2" => 2.2e-5, "B_1_1" => 1e-5, "AP_ORDER" => 2, "AP_2_0" => -3.3e-5, "BP_ORDER" => 2, "BP_0_2" => -2.2e-5),
        vcat(sky("TAN"), headercards("CTYPE1A" => "GLON-CAR", "CTYPE2A" => "GLAT-CAR", "CRPIX1A" => 1.0, "CRPIX2A" => 1.0, "CDELT1A" => 1.0, "CDELT2A" => 1.0, "WCSNAMEA" => "Galactic")))
    for (ctype, unit, value, step) in (("FREQ", "Hz", 1.42e9, 1e5), ("FREQ-LOG", "Hz", 1.42e9, 1e-4), ("VRAD", "m/s", 1e4, 100.0), ("WAVE", "m", 5e-7, 1e-10), ("WAVE-LOG", "m", 5e-7, 1e-6),
            ("AWAV", "m", 5e-7, 1e-10), ("VOPT", "m/s", 1e4, 100.0), ("VOPT-F2W", "m/s", 1e4, 100.0), ("ZOPT", "", 0.01, 1e-5), ("VELO", "m/s", 1e4, 100.0), ("BETA", "", 0.01, 1e-5),
            ("ENER", "J", 1e-19, 1e-22), ("WAVN", "m^-1", 2e6, 100.0))
        push!(headers, headercards("CTYPE1" => ctype, "CRPIX1" => 3.5, "CRVAL1" => value, "CDELT1" => step, "CUNIT1" => unit, "RESTFRQ" => 1.42040575e9, "RESTWAV" => 0.21, "SPECSYS" => "LSRK"))
    end
    push!(headers, headercards("CTYPE1" => "RA---SIN", "CTYPE2" => "DEC--SIN", "CTYPE3" => "FREQ", "CRPIX1" => 3.5, "CRPIX2" => 2.5, "CRPIX3" => 2.0, "CDELT1" => -0.003, "CDELT2" => 0.003, "CDELT3" => 1e5,
            "CRVAL1" => 45.83, "CRVAL2" => 63.57, "CRVAL3" => 1.42e9, "CUNIT1" => "deg", "CUNIT2" => "deg", "CUNIT3" => "Hz", "RESTFRQ" => 1.42040575e9, "RADESYS" => "ICRS", "SPECSYS" => "LSRK"),
        headercards("CTYPE1" => "TIME", "CRPIX1" => 1.0, "CRVAL1" => 0.0, "CDELT1" => 10.0, "CUNIT1" => "s", "MJDREF" => 55197.0, "TIMESYS" => "TT", "TIMEUNIT" => "s"),
        headercards("CTYPE1" => "X", "CTYPE2" => "Y", "CRPIX1" => 1.0, "CRPIX2" => 1.0, "CRVAL1" => 10.0, "CRVAL2" => 20.0, "CDELT1" => 2.0, "CDELT2" => 3.0))
    #  (the units of the package are registered when it is loaded, which is not while it is compiled, so they are registered for the workload)
    Unitful.register(FITSUnits)
    @compile_workload begin
        Logging.with_logger(Logging.NullLogger()) do
            for header in headers
                naxes = count(card -> startswith(card.key, "CTYPE") && isdigit(card.key[end]), header)
                data = zeros(Int16, ntuple(_ -> 2, naxes)...)
                io = IOBuffer()
                write(io, [HDU(Primary, data, header)])
                wcs = fits(seekstart(io))[1].wcs.default
                pixel = fill(2.0, wcs.naxes)
                wcs.backward(wcs(pixel))
            end
        end
    end
end

#  The units that the workloads parse are not kept, since the caches are those of the package when it is loaded
@setup_workload begin
    @compile_workload begin
        empty!(UNIT_CACHE)
        empty!(PARSEUNIT_CACHE)
    end
end

#  Files that are compressed as a whole (gzip, and compress, which the package has no function to make, so the bytes of a file of the image `Int16[1 2; 3 4]` that compress made are here), and
#  are read from a file, from memory, and from a stream, and the images and the tables that are read from a file that is not compressed (the files that are remote are not read: the downloader
#  keeps a timer that the precompilation waits for)
@setup_workload begin
    compressed = hex2bytes("1f9d9053923481c2a40808103d0e2a5cc8b021958610234a9c385148122a50926039989022c418363c8a1c49d149102c49a628ec4852a18c9630619a" *
        "44392506c798075fe2dc3971664a9d2c61eae44994611127448a2a5dcab4a9d3a750a34a9d4ab5aad5ab58b36addcab5abd7af60c38a1d4bb6acd9b3" *
        "68d3aa5dcbb6addbb770e3ca9d4bb7aeddbb78f3eaddfb1440000003000800400080e1c388132b5eccb8b1e3c790234b9e4cb9b2e5cb98336bdeccb9" *
        "b3e7cfa0438b1e4dbab4e9d3a853ab5ecdbab5ebd7b063cb9e4dbbb6eddbb873ebdecdbbb7efdfc0830b1f4ebcb8f1e3c8932b5fcebcb9f3e79a01")
    images = [HDU(Primary, T[1 2; 3 4]) for T in (UInt8, Int16, Int32, Int64, Float32, Float64)]
    tables = [HDU(Primary), HDU(Bintable, (a = Int32[1, 2], b = [1.5, 2.5]))]
    @compile_workload begin
        for hdus in [[[image] for image in images]; [tables]]
            io = IOBuffer()
            write(io, hdus)
            gzipped = encode(Gzip{UInt8}(), take!(io))
            k = length(hdus)
            mktempdir() do dir
                plain, gz, z = joinpath(dir, "file.fits"), joinpath(dir, "file.fits.gz"), joinpath(dir, "file.fits.Z")
                write(plain, hdus)
                write(gz, gzipped)
                write(z, compressed)
                fits(plain)[k].data
                fits(gz)[k].data
                fits(IOBuffer(gzipped))[k].data
                open(io -> fits(io)[k].data, gz)
                length(hdus) == 1 && (fits(z)[1].data; fits(IOBuffer(compressed))[1].data)
                #  A remote file is read from the file that it is downloaded to, by a downloader that does not keep a timer (the grace period is 0) that the precompilation waits for
                fits(downloadfile("file://" * (length(hdus) == 1 ? gz : plain); downloader = Downloads.Downloader(grace = 0)))[k].data
            end
        end
    end
end

#  The workload of the extensions that read files that are compressed as a whole with bzip2, xz, or zip (see `ext`): the images of each type of number and tables are written to the bytes
#  of a file, which `compress` makes the bytes of the compressed file of, and read from a file that is not compressed, a compressed file, memory, and a stream. The extensions run it as
#  they are compiled, since the packages that they load (TranscodingStreams) change the methods that the reads of every file call, which are compiled again, unless the extension has them.
#  `name` is the name of the compressed file.
function wholeworkload(compress::Function, name::AbstractString)
    types = (UInt8, Int16, Int32, Int64, Float32, Float64)
    rows = 4
    sets = [[[HDU(Primary, T[1 2; 3 4])] for T in types];
        [[HDU(Primary), HDU(Bintable, (a = Int32[1:rows;], b = [1.5i for i in 1:rows], c = ["row$i" for i in 1:rows]))],
         [HDU(Primary), HDU(Bintable, (a = Int16[1:rows;], b = Float32[1:rows;]))]]]
    for hdus in sets
        io = IOBuffer()
        write(io, hdus)
        bytes = take!(io)
        packed = compress(bytes)
        k = length(hdus)
        mktempdir() do dir
            plain, file = joinpath(dir, "file.fits"), joinpath(dir, name)
            write(plain, bytes)
            write(file, packed)
            fits(plain)[k].data
            fits(file)[k].data
            fits(IOBuffer(packed))[k].data
            open(io -> fits(io)[k].data, file)
        end
    end
    nothing
end

#  The workload of an extension that reads files of a compression: one image is written to the bytes of a file, which `compress` makes the bytes of the compressed file of, and read from
#  the compressed file and from memory, so that the decompression is compiled (the other reads are compiled by `wholeworkload`)
function codecworkload(compress::Function, name::AbstractString)
    io = IOBuffer()
    write(io, [HDU(Primary, Int16[1 2; 3 4])])
    packed = compress(take!(io))
    mktempdir() do dir
        file = joinpath(dir, name)
        write(file, packed)
        fits(file)[1].data
        fits(IOBuffer(packed))[1].data
    end
    nothing
end
