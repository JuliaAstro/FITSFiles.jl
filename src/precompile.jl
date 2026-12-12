####    The code that is compiled when the package is, so that it is not when the data of the first HDU are read

using PrecompileTools: @setup_workload, @compile_workload

#  Random groups, whose parameters and array are the stored values, are scaled, or have undefined values, read as columns, as records, and with the
#  stored values only, from memory and from a file, which maps the data
@setup_workload begin
    groups, shape = 4, (3, 2)
    array(T) = reshape(T[1:groups*prod(shape);], groups, shape...)
    plain = (UU = Float32[1:groups;], DATE = Float32[1:groups;] .+ 0.5f0, data = array(Float32))
    integers = (UU = Int16[1:groups;], DATE = Int16[1:groups;], data = replace(array(Int16), 7 => Int16(-1)))
    scales = Card{<:Any}[Card("BLANK", -1), Card("BSCALE", 0.5), Card("BZERO", 3.0), Card("PSCAL1", 0.25), Card("PZERO1", 2.0)]
    @compile_workload begin
        for hdu in (HDU(Random, plain), HDU(Random, plain, Card{<:Any}[Card("PSCAL1", 2.0), Card("PZERO1", 1.0), Card("BSCALE", 2.0), Card("BZERO", 3.0)]),
            HDU(Random, integers, scales))
            io = IOBuffer()
            write(io, [hdu])
            for kwds in ((;), (; record = true), (; scale = false))
                hdus = fits(seekstart(io); kwds...)
                hdus[1].data
            end
            #  and from a file, whose data are read when they are asked for, or are mapped, and are copied
            mktempdir() do dir
                path = joinpath(dir, "groups.fits")
                write(path, [hdu])
                fits(path)[1].data
                map(collect, fits(path; access = :mapped)[1].data)
            end
        end
    end
end
