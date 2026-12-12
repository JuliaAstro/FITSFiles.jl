#  Compare the times of FITSFiles with those of cfitsio, which is called through the thin wrapper CFITSIO.jl, and of astropy.io.fits, which
#  is timed by astropyfits.py. The tables of the Performance page of the documentation are the output of this script. The Python that has astropy
#  is `python3`, or the one of the environment variable PYTHON; the column of astropy is empty if it has none.
#
#      julia --project=benchmark -e 'using Pkg; Pkg.instantiate()'
#      julia --project=benchmark -t 1 benchmark/benchmarks.jl
#      julia --project=benchmark -t auto benchmark/benchmarks.jl

using BenchmarkTools, Printf, Random
using CFITSIO
using FITSFiles
using FITSFiles: HDU, Primary, Bintable, ZImage, Card, Rice, Gzip, fits

BenchmarkTools.DEFAULT_PARAMETERS.samples = 20
BenchmarkTools.DEFAULT_PARAMETERS.seconds = 10

const DIR = mktempdir()
path(name) = joinpath(DIR, name)

#  The times are printed at the end, when those of astropy are known
const results = Vector{Any}()

section(title) = push!(results, title)
report(name, key, ours, theirs) = push!(results, (; name, key, ours, theirs))

function printresults(astropy)
    for result in results
        if result isa String
            print("\n### $result\n\n| Operation | FITSFiles (ms) | cfitsio (ms) | astropy (ms) | / cfitsio | / astropy |\n|:--|--:|--:|--:|--:|--:|\n")
        else
            (; name, key, ours, theirs) = result
            other = get(astropy, key, NaN)
            @printf("| %-58s | %8.2f | %8.2f | %8.2f | %5.2f | %5.2f |\n", name, 1e3ours, 1e3theirs, 1e3other, ours / theirs, ours / other)
        end
    end
end

#  Run astropyfits.py, which reads the files of this script, and writes its own
function astropytimes()
    python = get(ENV, "PYTHON", "python3")
    if !success(`$python -c "import astropy"`)
        @warn "$python has no astropy, so it is not compared. Set the environment variable PYTHON to one that has."
        return Dict{String, Float64}()
    end
    lines = split.(eachline(`$python $(joinpath(@__DIR__, "astropyfits.py")) $DIR`), '\t')
    println(only(value for (key, value) in lines if key == "version"))
    Dict(String(key) => parse(Float64, value) for (key, value) in lines if key != "version")
end

#  The time of writing a new file
macro writing(file, expression)
    esc(:(@belapsed $expression setup = rm($(Expr(:$, file)), force = true) evals = 1))
end

#######  cfitsio

function cfitsio(f, file, mode = CFITSIO.READONLY)
    handle = fits_open_file(file, mode)
    try f(handle) finally fits_close_file(handle) end
end

function cfitsiocreate(f, file)
    handle = fits_create_file(file)
    try f(handle) finally fits_close_file(handle) end
end

readimage(file, ::Type{T}, dims, hdu = 1) where {T} = cfitsio(file) do f
    fits_movabs_hdu(f, hdu)
    data = Array{T}(undef, dims)
    fits_read_pix(f, [1, 1], length(data), data)
    data
end

writeimage(file, data::Array{T}) where {T} = cfitsiocreate(file) do f
    fits_create_img(f, T, collect(size(data)))
    fits_write_pix(f, [1, 1], length(data), data)
end

#  Columns are read or written whole, or in blocks of the number of rows that cfitsio recommends
blocks(f, rows, chunked) = Iterators.partition(1:rows, chunked ? fits_get_rowsize(f) : rows)

readtable(file, types, rows; chunked = false) = cfitsio(file) do f
    fits_movabs_hdu(f, 2)
    columns = map(T -> T === String ? [" "^8 for _ in 1:rows] : Vector{T}(undef, rows), types)
    for block in blocks(f, rows, chunked), (j, column) in enumerate(columns)
        values = column[block]
        fits_read_col(f, j, first(block), 1, values)
        column[block] = values
    end
    columns
end

writetable(file, columns, forms; chunked = false) = cfitsiocreate(file) do f
    rows = length(first(columns))
    fits_create_binary_tbl(f, 0, [(string(name), form) for (name, form) in zip(keys(columns), forms)], "table")
    for block in blocks(f, rows, chunked), (j, column) in enumerate(columns)
        fits_write_col(f, j, first(block), 1, chunked ? column[block] : column)
    end
end

readheader(file) = cfitsio(file) do f
    [fits_read_keyn(f, i) for i in 1:first(fits_get_hdrspace(f))]
end

#  The parameters and the array of random groups, which are mapped and then copied
collectall(file) = map(collect, values(fits(file; access = :mapped)[1].data))

readkeyword(file, name) = cfitsio(f -> fits_read_keyword(f, name), file)

readfirst(file, column, n) = cfitsio(file) do f
    fits_movabs_hdu(f, 2)
    values = Vector{Float64}(undef, n)
    fits_read_col(f, column, 1, 1, values)
    values
end

#######  Data

Random.seed!(1)

const N = 2048
const smooth = [1000 + 200 * sin(x / 50) * cos(y / 70) for x in 0:N-1, y in 0:N-1]
const images = (
    Int16   = round.(Int16, smooth .+ 5 .* randn(N, N)),
    Int32   = round.(Int32, 10 .* smooth .+ 20 .* randn(N, N)),
    Float32 = Float32.(smooth .+ 5 .* randn(N, N)))

const ROWS = 1_000_000
const numbers = (i = rand(Int32(1):Int32(10^6), ROWS), f = rand(Float32, ROWS), d = rand(ROWS), s = rand(Int16(1):Int16(1000), ROWS))
const numberforms = ("1J", "1E", "1D", "1I")

const strings = (name = [@sprintf("obj%05d", i % 100_000) for i in 1:200_000], id = Int32.(1:200_000))
const stringforms = ("8A", "1J")

const GROUPS = 50_000
const groups = (UU = rand(Float32, GROUPS), DATE = rand(Float32, GROUPS), data = rand(Float32, GROUPS, 3, 4, 8))

const keywords = ["KEY$(lpad(j, 4, '0'))" for j in 1:1000]

#######  Benchmarks

println("Julia $VERSION, cfitsio $(CFITSIO.libcfitsio_version()), $(Sys.cpu_info()[1].model), $(Threads.nthreads()) thread(s)")

section("Uncompressed images, 2048 × 2048")
for (T, image) in pairs(images)
    theirs, ours = path("image_$T.fits"), path("written_$T.fits")
    writeimage(theirs, image)
    @assert fits(theirs)[1].data == readimage(theirs, eltype(image), size(image)) == image
    report("read $T", "read $T", (@belapsed fits($theirs)[1].data), @belapsed readimage($theirs, $(eltype(image)), $(size(image))))
    report("write $T", "write $T", (@writing ours write($ours, [HDU(Primary, $image)])), @writing ours writeimage($ours, $image))
end

section("Binary table, 10⁶ rows of Int32, Float32, Float64, and Int16")
let theirs = path("table.fits"), ours = path("table_written.fits"), types = eltype.(values(numbers))
    writetable(theirs, numbers, numberforms)
    @assert values(fits(theirs)[2].data) == readtable(theirs, types, ROWS) == values(numbers)
    read = @belapsed fits($theirs)[2].data
    report("read (cfitsio a column at a time)", "read table", read, @belapsed readtable($theirs, $types, ROWS))
    report("read (cfitsio in blocks of rows)", "read table", read, @belapsed readtable($theirs, $types, ROWS; chunked = true))
    wrote = @writing ours write($ours, [HDU(Primary), HDU(Bintable, numbers)])
    report("write (cfitsio a column at a time)", "write table", wrote, @writing ours writetable($ours, numbers, numberforms))
    report("write (cfitsio in blocks of rows)", "write table", wrote, @writing ours writetable($ours, numbers, numberforms; chunked = true))
    report("first 1000 values of a column (FITSFiles :mapped)", "first",
        (@belapsed fits($theirs; access = :mapped)[2].data.d[1:1000]), @belapsed readfirst($theirs, 3, 1000))
end

section("Binary table, 200 000 rows of an 8-character string and an Int32")
let theirs = path("strings.fits"), ours = path("strings_written.fits"), types = (String, Int32)
    writetable(theirs, strings, stringforms; chunked = true)
    @assert values(fits(theirs)[2].data) == readtable(theirs, types, 200_000) == values(strings)
    report("read", "read strings", (@belapsed fits($theirs)[2].data), @belapsed readtable($theirs, $types, 200_000; chunked = true))
    report("write", "write strings", (@writing ours write($ours, [HDU(Primary), HDU(Bintable, strings)])),
        @writing ours writetable($ours, strings, stringforms; chunked = true))
end

section("Random groups, 50 000 groups of 2 parameters and an array of 3 × 4 × 8 Float32")
let theirs = path("groups.fits"), ours = path("groups_written.fits")
    write(theirs, [HDU(FITSFiles.Random, groups)])
    @assert values(fits(theirs)[1].data) == values(groups)
    @assert collectall(theirs) == values(groups)
    report("read", "read groups", (@belapsed fits($theirs)[1].data), NaN)
    report("read mapped, and copy the parameters and the array", "mapped groups", (@belapsed collectall($theirs)), NaN)
    report("write", "write groups", (@writing ours write($ours, [HDU(FITSFiles.Random, $groups)])), NaN)
end

section("Header of 1000 keywords")
let file = path("header.fits")
    write(file, [HDU(Primary, Int16[1 2; 3 4], [Card(name, j, "comment $j") for (j, name) in enumerate(keywords)])])
    report("open and read all of the keywords", "header", (@belapsed fits($file)[1].cards), @belapsed readheader($file))
    report("open and read one keyword", "keyword", (@belapsed fits($file)[1].cards["KEY0500"]), @belapsed readkeyword($file, "KEY0500"))
end

section("Tile-compressed images, 2048 × 2048, a row in each tile")
for (label, key, code, compression, image) in (
        ("RICE_1 Int16", "rice_Int16", "R", Rice{Int16}(; blocksize = 32, npix = 1), images.Int16),
        ("RICE_1 Float32 (quantized)", "rice_Float32", "R", Rice{Int32}(; blocksize = 32, npix = 1), images.Float32),
        ("GZIP_1 Int16", "gzip_Int16", "G", Gzip{Int16}(), images.Int16))
    theirs, ours = path("$key.fits"), path("written_$key.fits")
    spec(file) = "$file[compress $code $N,1]"
    hdus(image) = [HDU(Primary), HDU(ZImage, image; compression, tile = (N, 1))]
    rm.((theirs, ours), force = true)
    writeimage(spec(theirs), image)
    write(ours, hdus(image))
    @assert fits(theirs)[2].data == readimage(theirs, eltype(image), size(image), 2)
    sizes = @sprintf("%.0f%% and %.0f%%", 100filesize(ours) / sizeof(image), 100filesize(theirs) / sizeof(image))
    report("read $label", "read $key", (@belapsed fits($theirs)[2].data), @belapsed readimage($theirs, $(eltype(image)), $(size(image)), 2))
    report("write $label (sizes $sizes)", "write $key", (@writing ours write($ours, $hdus($image))),
        @writing ours writeimage($spec($ours), $image))
end

#######  astropy

let astropy = astropytimes()
    #  The files that astropy wrote have the data that were read
    if !isempty(astropy)
        for (T, image) in pairs(images)
            @assert fits(path("astropy_image_$T.fits"))[1].data == image
        end
        @assert values(fits(path("astropy_table.fits"))[2].data) == values(numbers)
        @assert values(fits(path("astropy_strings.fits"))[2].data) == values(strings)
        @assert values(fits(path("astropy_groups.fits"))[1].data) == values(groups)
        @assert fits(path("astropy_rice_Int16.fits"))[2].data == fits(path("astropy_gzip_Int16.fits"))[2].data == images.Int16
        @assert maximum(abs, fits(path("astropy_rice_Float32.fits"))[2].data .- images.Float32) < 5
        for (key, image) in (("rice_Int16", images.Int16), ("rice_Float32", images.Float32), ("gzip_Int16", images.Int16))
            @printf("size of %s written by astropy: %.0f%%\n", key, 100filesize(path("astropy_$key.fits")) / sizeof(image))
        end
    end
    printresults(astropy)
end
