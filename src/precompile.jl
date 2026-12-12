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
            write(IOBuffer(), [hdu]; check = false)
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
