using Sockets: Sockets
using Base64: base64decode
using CodecZlib: CodecZlib, transcode
using CodecBzip2: CodecBzip2
using CodecXz: CodecXz
using ZipArchives: ZipArchives

#  A file that compress makes, of the bytes `data`, with codes of at most `bits` bits and the table that is cleared when it is full, which is the encoder of the file that the
#  tests read. The codes are put in blocks of 8, which are padded when the number of bits changes (see `FITSFiles.uncompress`).
function compressed(data::Vector{UInt8}; bits::Integer = 16)
    maxmaxcode = 1 << bits
    out = UInt8[0x1f, 0x9d, UInt8(bits) | 0x80]
    block, offset = zeros(UInt8, 17), 0
    nbits, maxcode, freeent, clear = 9, (1 << 9) - 1, 257, false
    function flush!(n)
        append!(out, block[1:n])
        fill!(block, 0)
        offset = 0
    end
    function put!(code)
        for b in 0:nbits - 1
            (code >> b) & 1 == 1 && (block[1 + (offset + b) >> 3] |= UInt8(1) << ((offset + b) & 7))
        end
        offset += nbits
        offset == 8 * nbits && flush!(nbits)
        if freeent > maxcode || clear
            offset > 0 && flush!(nbits)
            if clear
                nbits, maxcode, clear = 9, (1 << 9) - 1, false
            else
                nbits += 1
                maxcode = nbits == bits ? maxmaxcode : (1 << nbits) - 1
            end
        end
    end
    table = Dict{Tuple{Int, UInt8}, Int}()
    ent = Int(data[1])
    for c in @view data[2:end]
        code = get(table, (ent, c), 0)
        if code != 0
            ent = code
            continue
        end
        put!(ent)
        if freeent < maxmaxcode
            table[(ent, c)] = freeent
            freeent += 1
        else
            empty!(table)
            freeent = 257
            clear = true
            put!(256)
        end
        ent = Int(c)
    end
    put!(ent)
    offset > 0 && flush!(cld(offset, 8))
    out
end

@testset "files that are compressed as a whole, and remote files" begin
    text = Vector{UInt8}(join((string(i * i % 997) for i in 1:1100), " "))
    fixture = base64decode(
        "H52KMUDQAJEDRAwbIGTUADEDIY2CNgbiCBgDBgyDMijSGHiwYIwcCGUoTFgjJI6CM2QMbBiQhkWBNFriGFhDRsEaNxDaGGkj" *
        "J4gbNn/OBDEzYI6XIAPKuEFQhsEaBUXiSJgDJVCYTGsOtAFjBggbQ3MyxVGT4AyUFEUmjLFwRkWBMLLC0Bn359uJC3OoncGR" *
        "xkKFU2fc8PrwIteCgy+S9ZrjxtSKU2UIZggWRA0YAW00/DmYYAynJQ1WZbhRYI7MLn+eJli6olOFBWNOxYmYhtOjTG8wVekw" *
        "RtajP23ktY1xJYyFNHBM7ekVB1fLr2kQ3qw5IA4ZgS9Kbsn361miNBDWiGwj9vWvjT1z3DwDp2Ucio8z/BvR9EKgU0F6ldEV" *
        "plOwjMmAkG8D2ZbZDRfpRZFuAqX01UmsRfaZQDfcl9pbS910GVGSGYQZQ4595V4OM0SmkmUwIAYSUYHdANFVIO3Wk2U2IOQc" *
        "U74RFqJjeTHl0lRABfRdezpVSNCKKf1HA1ONGafTZI1dNAMMy/lF0FApLXcDRSjVaNdC5Qmklm44TvaQje6J5NV4+dXQ1lLo" *
        "AVngQxyGROV7BTXmVEMX3bCkQd/VMGVTXqUU0JaP8QedUSfO4OBgHtUQUEm3GXlWcxg6KJxXLqI4EIlCaqbaQJIZJpyHC9VQ" *
        "Wg5kNWidTykhpNtfQYHlVAypQfUbdAniQJikngUGnHNCTjbRa3pxppSbP5WYkIB27SdfeQMmCxaOODAFVrWGkZjQhwia2Kdb" *
        "Cf2Z02vnwSfkSDO1iNBR0+Xl5WVO5cpgDB999Rx/sgI7pXUbuvSpe5LeB2Z3HwFpw7oFneRQZcQtvNBHnCI4322OWpZvRdrm" *
        "QKpzRDG4JKeZVbaUYltSOBaYyU75KVuWkYsrYl6WmKh39DUHXE23huZYbHDOiCBC7SXobURKrebxRVCRuuFRqZ4q0ljKWabq" *
        "s04pd9PCCbVH0J3jheSlx2AG5VZb6El5nk85xTbjQWPNa/FS706EXkv94TvWoKqSl1+2dnGH46kn/dfoeKxxuDVak97HqmXh" *
        "UeUQkKO52VYMnDbnIFRE7wSoYunVGJt0a+XpMWc0hcbXRZ+9i+9PHz60H+C+hqzlVMlpN9SwOdwnn6RMOaoRk5479h8MBWJH" *
        "kkS3pfhTTJYZGZNSdEKoF5BXLYx7zQcZZHLWRg62prd+Xe5Rq4I21ae18xJnm5QvxXDe2NVPBpS2+UpKmPNT7lZXRR4x1v11" *
        "Aw22VeQlXbQk0ae7RepmByk24KfQZ9tcXX56BVZmGdG4Zl1+7S+kv/0ptBvmBqWMuVFr7sZY1b3nN+hREsFHFOK+TnVdfAO5" *
        "2OeOleXU59UV9pnc80BuWOFAOfVZmW6Ux8e8Ys6SNZVyCSJvVoKIsxrZmkx6hfmCSmFOUvD9tYd3S+lflpWoO2Vmt5/N1ZUt" *
        "Y9DjStSA+7KHK0OnLynecxHJ2t11Lw/oVUVR1dU/XDdh/lW+9xMFJZ1eyr/nS+9D/p+XLt6maPrymy8Qs1Bl3pyRah0UWPfh" *
        "6SQ/Z7cpD6FKsb2Ok4VGOX+eQskvh7xQt3mOa/DkAg/7QiflpXuB8H0VYrZT1Y6dj94iaNTrrZPGtM9+Hklqvht5JTpR6WEu" *
        "peecE/VooZhb7bh5kkMu6+PMujVpmNfluRLiO0mU7EHI2f86qzLOlhxRg+oNl1flGWU33dEr5iXcAgkdJqzzA1cozDvlaaWA" *
        "4oF8VGRel2QdhCKBdrVyJmZ1KtQkMX360lShZpS3RcNepJi5QciWeGqdpJ2omk28Z9U5DUinoEbB7DJ6WSPHYLZKWVwjkC11" *
        "lu1uIJfHUV2S5plxe07pxvrRMLtfmcMMBZUTl8t1Z2TBBLknMFEb/vsTsPzqy3r+IjMNw21eSpdXf4LZmBxD7H6InVPnlpsb" *
        "uSL1eSd/mXn7kWEgy68t4B/9tyJ/92H+rKzOKnRfyjZlPaGjcQsJ3Gm4A8vqmopCZVl6uBp2nkiIWQpttg6Ry2qqrU0r9aAu" *
        "riQqqJ6qJuJ+Dk4kpbeNRd3zoUM6qBdNGWHUp/wMZURozKx/52fwz+mJ57dTXecQnX7GyRCcvadatZpEuXcmoLmJrFaYW7bl" *
        "Zb49rfv3VlZOmZ/FmgU/F0F+fvVnkkcW2ZbqiGUEV365tbrkY53dSKPYxGt7lWANUy6e8yJ96qxwwYdYkXUduqldp2/5edGS" *
        "f03o8XIQSncrgwp+ZbGBBvnZlE61b/Raf/r9pPxD9K20EHypwjdfma5vlV5yr4WJ+ExPxtbddgwppnx1DYZEelnOGdZZctlN" *
        "fKLHTuWUKnAx7RY5g7g9D1qnspHkEQy3leYiahc9JGRrlbvulG5eaSbehw1FNhlkBIW4WLOGOV8YiPshjmtbn6qFl12G1XWZ" *
        "Q3W5pR3Mn+1p1HdkOSXWg1v1pxVWICIblfJs5fka8Ua9VJRQAwH1ok4j4SReUMnNibeUXKf0cVShiTTxih0Z1FpGHiqGmmmU" *
        "keQ9QQIZBALrAhHkPUmUmfaVRBTFn5FBrYX5UUgjKWQSSo1y7dJFG8lEU1A46cQT20E5JhH0RyXINZzJshWV8jZZVe+fWn3V" *
        "H1gDiUVUWSSihdFrMLt1kUty0ZXbXTDrtWdffyEuGGHAHdasYuk39tidkgVf2WWZbaYbYxOG9hFKpT2E2vpGtQbDa1AJJH/0" *
        "tTWf226Rx/Rbn6d6fGuj8iWnZXPPlaXSdE9ap/yg2zW41Vk=")

    @testset "compress, the .Z file" begin
        #  a file that compress made, of 4261 bytes of 10-bit codes at most, which has a cleared table, and the files of an encoder that has a table of 9 to 16 bits
        @test FITSFiles.uncompress(fixture) == text
        for bits in (9, 10, 12, 16), data in (Vector{UInt8}(repeat("the quick brown fox ", 800)), rand(UInt8, 40_000), rand(UInt8[0, 0, 1, 2], 30_000), zeros(UInt8, 20_000), UInt8[5])
            @test FITSFiles.uncompress(compressed(data; bits)) == data
        end
        #  the encoder makes the files of compress, which gzip uncompresses too, and a file that compress makes is read, if they are installed
        data = rand(UInt8[0, 0, 0, 1, 2, 3, 255], 70_000)
        if !isnothing(Sys.which("gzip"))
            for bits in (12, 16)
                @test read(pipeline(IOBuffer(compressed(data; bits)), `gzip -dc`)) == data
            end
        end
        if !isnothing(Sys.which("compress"))
            mktempdir() do dir
                file = joinpath(dir, "data.bin")
                for bits in (9, 12, 16)
                    write(file, data)
                    run(`compress -f -b $bits $file`)
                    @test FITSFiles.uncompress(read(file * ".Z")) == data
                end
            end
        end

        #  the files that are not made by compress, and the file that is corrupt
        @testthrows ArgumentError "begins with the bytes 1f 9d" FITSFiles.uncompress(UInt8[0x1f, 0x8b, 0x00])
        @testthrows ArgumentError "not 9 to 16" FITSFiles.uncompress(UInt8[0x1f, 0x9d, 0x88, 0x00, 0x00])
        @testthrows ArgumentError "not 9 to 16" FITSFiles.uncompress(UInt8[0x1f, 0x9d, 0x90 | 0x20, 0x00, 0x00])
        @testthrows ArgumentError "is not a byte" FITSFiles.uncompress(UInt8[0x1f, 0x9d, 0x90, 0x00, 0x01])
        @testthrows ArgumentError "is not in its table" FITSFiles.uncompress(UInt8[0x1f, 0x9d, 0x90, 0x41, 0x58, 0x02])
        @test isempty(FITSFiles.uncompress(UInt8[0x1f, 0x9d, 0x90]))
        #  a file that ends in the middle of a block has the codes of the bits that it has, and a block of less than one code has none
        distinct = UInt8.(1:100)
        stream = compressed(distinct)
        @test FITSFiles.uncompress(stream[1:3 + 18 + 1]) == distinct[1:16] && FITSFiles.uncompress(stream[1:3 + 18 + 5]) == distinct[1:16 + 4]

    end

    #  the HDUs of a file that is compressed by compress, or by gzip, whatever its name, are read from memory
    hdus = [HDU(Primary, Int16[1 2; 3 4]), HDU(Bintable, (a = collect(1:3), b = ["x", "y", "z"]))]
    buffer = IOBuffer(); write(buffer, hdus); raw = take!(buffer)
    gzipped(bytes) = transcode(CodecZlib.GzipCompressor, bytes)
    read_(file; kwds...) = (hdus = fits(file; kwds...); (hdus[1].data, hdus[2].data))
    expected = (Int16[1 2; 3 4], (a = [1, 2, 3], b = ["x", "y", "z"]))
    fileurl(path) = "file://" * path
    XZMAGICBYTES = FITSFiles.XZMAGIC

    @testset "the .Z file is read by fits" begin
        mktempdir() do dir
            z, odd = joinpath(dir, "image.fits.Z"), joinpath(dir, "image.fits")
            write(z, compressed(raw; bits = 12)); write(odd, compressed(raw))
            for name in (z, odd), access in (:lazy, :memory)
                @test read_(name; access) == expected
            end
            @test FITSFiles.wholecompression(IOBuffer(compressed(raw))) === :compress && FITSFiles.wholecompression(IOBuffer(gzipped(raw))) === :gzip &&
                isnothing(FITSFiles.wholecompression(IOBuffer(raw)))
            @testthrows ArgumentError "(compress)" fits(z; access = :mapped)
            out = joinpath(dir, "out.fits")
            write(out, fits(z))
            @test read(out) == raw
        end
    end

    @testset "bzip2, xz, and zip files" begin
        bzipped(bytes) = transcode(CodecBzip2.Bzip2Compressor, bytes)
        xzipped(bytes) = transcode(CodecXz.XzCompressor, bytes)
        function zipped(files...)
            io = IOBuffer()
            ZipArchives.ZipWriter(io) do writer
                for (name, bytes) in files
                    if endswith(name, "/")
                        ZipArchives.zip_mkdir(writer, chop(name))
                    else
                        ZipArchives.zip_newfile(writer, name)
                        write(writer, bytes)
                    end
                end
            end
            take!(io)
        end

        #  the kind of file is its first bytes
        for (kind, bytes) in (:bzip2 => bzipped(raw), :xz => xzipped(raw), :zip => zipped("image.fits" => raw))
            @test FITSFiles.wholecompression(IOBuffer(bytes)) === kind
        end
        @test isnothing(FITSFiles.wholecompression(IOBuffer(UInt8[0x42, 0x5a]))) && isnothing(FITSFiles.wholecompression(IOBuffer(UInt8[])))

        mktempdir() do dir
            bz, xz, zipfile = joinpath(dir, "image.fits.bz2"), joinpath(dir, "image.fits.xz"), joinpath(dir, "image.zip")
            write(bz, bzipped(raw)); write(xz, xzipped(raw)); write(zipfile, zipped("image.fits" => raw))
            for name in (bz, xz, zipfile), access in (:lazy, :memory)
                @test read_(name; access) == expected
            end
            @test read_(fileurl(xz)) == expected
            @testthrows ArgumentError "(bzip2)" fits(bz; access = :mapped)
            #  a file of several bzip2 streams is the bytes of all of them
            half = length(raw) ÷ 2
            write(bz, vcat(bzipped(raw[1:half]), bzipped(raw[half + 1:end])))
            @test read_(bz) == expected
        end

        #  a zip file has the file that is the only file, or that has a FITS name, whose bytes are compressed or not, and directories do not count
        @test read_(IOBuffer(zipped("data/" => UInt8[], "data/readme" => UInt8[1, 2], "data/image.FITS" => raw))) == expected
        @test read_(IOBuffer(zipped("whatever.dat" => raw))) == expected
        @test read_(IOBuffer(zipped("image.fits.gz" => gzipped(raw), "notes.txt" => UInt8[1]))) == expected
        @testthrows ArgumentError "none of which is" fits(IOBuffer(zipped("a.txt" => UInt8[1], "b.txt" => UInt8[2])))
        @testthrows ArgumentError "more than one of which is" fits(IOBuffer(zipped("a.fits" => raw, "b.fits" => raw)))
        @testthrows ArgumentError "none of which is" fits(IOBuffer(zipped("dir/" => UInt8[])))

        #  the workloads of the extensions (which they run as they are compiled) read each file that they write, and the zip file that the extension of zip writes is read
        zipfile = Base.get_extension(FITSFiles, :ZipArchivesExt).zipfile
        FITSFiles.wholeworkload(gzipped, "file.fits.gz")
        FITSFiles.codecworkload(bzipped, "file.fits.bz2")
        FITSFiles.codecworkload(xzipped, "file.fits.xz")
        FITSFiles.codecworkload(zipfile, "file.zip")
        @test read_(IOBuffer(zipfile(raw))) == expected
        @test !isnothing(Base.get_extension(FITSFiles, :TranscodingStreamsExt))

        #  a file that is damaged is an error, and a file of a package that is not loaded says which one
        @testthrows ArgumentError "bzip2 file could not be uncompressed" fits(IOBuffer(vcat(UInt8[0x42, 0x5a, 0x68], rand(UInt8, 40))))
        @testthrows ArgumentError "xz file could not be uncompressed" fits(IOBuffer(vcat(XZMAGICBYTES, rand(UInt8, 40))))
        for (kind, bytes) in (:bzip2 => bzipped(raw), :xz => xzipped(raw), :zip => zipped("image.fits" => raw))
            package = FITSFiles.DECOMPRESSORPACKAGES[kind]
            saved = pop!(FITSFiles.DECOMPRESSORS, kind)
            try
                @testthrows ArgumentError "using $package" fits(IOBuffer(bytes))
            finally
                FITSFiles.DECOMPRESSORS[kind] = saved
            end
        end
    end

    @testset "remote files" begin
        mktempdir() do dir
            plain, gz, z = joinpath(dir, "image.fits"), joinpath(dir, "image.fits.gz"), joinpath(dir, "image.fits.Z")
            write(plain, raw); write(gz, gzipped(raw)); write(z, compressed(raw))

            #  a URL of the file scheme is downloaded to a file that is read as a file is, which is lazy or mapped, and compressed or not
            @test FITSFiles.isurl("https://example.com/a.fits") && FITSFiles.isurl("FTP://host/a.fits") && FITSFiles.isurl("file:///a.fits") && !FITSFiles.isurl("/data/a.fits") && !FITSFiles.isurl("C:\\a.fits")
            for file in (plain, gz, z)
                @test read_(fileurl(file)) == expected
            end
            lazy = fits(fileurl(plain))
            @test getfield(lazy[2], :data) isa FITSFiles.LazyArray && lazy[2].data == expected[2]
            @test fits(fileurl(plain); access = :mapped)[1].data == expected[1]
            @testthrows ArgumentError "could not be downloaded" fits(fileurl(joinpath(dir, "missing.fits")))

            #  a downloader without a grace period (the precompilation reads a file with one, see `precompile.jl`) downloads the file, and keeps no timer
            downloader = FITSFiles.Downloads.Downloader(grace = 0)
            downloaded = FITSFiles.downloadfile(fileurl(plain); downloader)
            @test read(downloaded) == read(plain) && fits(downloaded)[1].data == expected[1]
            @test isnothing(downloader.multi.timer)
            @testthrows ArgumentError "could not be downloaded" FITSFiles.downloadfile(fileurl(joinpath(dir, "missing.fits")); downloader)

            #  a file of a server that is on this computer
            files = Dict("/image.fits" => raw, "/image.fits.gz" => gzipped(raw), "/image.fits.Z" => compressed(raw))
            server = Sockets.listen(Sockets.IPv4(127, 0, 0, 1), 0)
            port = Int(Sockets.getsockname(server)[2])
            task = @async while isopen(server)
                socket = try; Sockets.accept(server); catch; break; end
                try
                    request = readline(socket)
                    while !isempty(strip(readline(socket))); end
                    path = split(request, ' ')[2]
                    body = get(files, path, nothing)
                    head = isnothing(body) ? "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n" :
                        "HTTP/1.1 200 OK\r\nContent-Length: $(length(body))\r\nConnection: close\r\n\r\n"
                    write(socket, head)
                    isnothing(body) || write(socket, body)
                finally
                    close(socket)
                end
            end
            proxies = ["http_proxy" => nothing, "HTTP_PROXY" => nothing, "no_proxy" => "127.0.0.1", "NO_PROXY" => "127.0.0.1"]
            withenv(proxies...) do
                for name in ("image.fits", "image.fits.gz", "image.fits.Z")
                    @test read_("http://127.0.0.1:$port/$name") == expected
                end
                @testthrows ArgumentError "could not be downloaded" fits("http://127.0.0.1:$port/missing.fits")
            end
            close(server)
        end
    end
end
