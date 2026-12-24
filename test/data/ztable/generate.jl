#  Makes the compressed tables that the tests of ZTable read (test/ztable_tests.jl) with the cfitsio library, whose compression of the table in the file NAME.expected.fits is NAME.fits. The
#  keywords FZTILELN, FZALGOR, and FZALGn of the header of the table (Sect. 10.3.3 of the standard) say how it is compressed. The files are not made when the tests run: they are in this directory.
#  Run it in an environment that has the CFITSIO and FITSFiles packages: julia --project=<that environment> generate.jl <this directory>
using CFITSIO
using FITSFiles: HDU, Bintable
const LIB = CFITSIO.libcfitsio
function check(s, what)
    s[] == 0 || error("$what failed with status $(s[])")
end
#  Write the table of the columns (name, TFORM, values) to `path`, with the keywords
function writetable(path, nrows, columns; keywords = ())
    f = CFITSIO.fits_create_file("!" * path)
    CFITSIO.fits_create_img(f, Int16, Int[])
    CFITSIO.fits_create_binary_tbl(f, nrows, [c[1] for c in columns], [c[2] for c in columns], fill("", length(columns)), "TAB")
    for (key, value) in keywords
        CFITSIO.fits_write_key(f, key, value, "")
    end
    for (j, (_, form, values)) in enumerate(columns)
        #  a column of no elements has no values to write
        isnothing(values) && continue
        if occursin("P", form)
            for (row, value) in enumerate(values)
                CFITSIO.fits_write_col(f, j, row, 1, value)
            end
        else
            CFITSIO.fits_write_col(f, j, 1, 1, values)
        end
    end
    CFITSIO.fits_close_file(f)
end
function compresstable(plain, path)
    inf = CFITSIO.fits_open_file(plain); CFITSIO.fits_movabs_hdu(inf, 2)
    outf = CFITSIO.fits_create_file("!" * path)
    CFITSIO.fits_create_img(outf, Int16, Int[])
    s = Ref{Cint}(0)
    ccall((:fits_compress_table, LIB), Cint, (Ptr{Cvoid}, Ptr{Cvoid}, Ptr{Cint}), inf.ptr, outf.ptr, s); check(s, "compress")
    CFITSIO.fits_close_file(outf); CFITSIO.fits_close_file(inf)
end
dir = isempty(ARGS) ? (@__DIR__) : ARGS[1]
mkpath(dir)
const N = 200
fixed(n = N) = [
    ("I16", "1I", Int16[mod(100i - 7 * (i % 3), 3000) for i in 1:n]),
    ("F32", "1E", Float32[1.5i + 0.25 * sin(i) for i in 1:n]),
    ("J3", "3J", Int32[1000i + 10k for k in 1:3, i in 1:n]),
    ("D", "1D", Float64[exp(i / 30) for i in 1:n]),
    ("S8", "8A", ["row$(i)" for i in 1:n]),
    ("B", "1B", UInt8[i % 7 for i in 1:n]),
    ("L", "1L", Bool[i % 3 == 0 for i in 1:n]),
]
wide(n = N) = [
    ("K", "1K", Int64[10^10 * i + i for i in 1:n]),
    ("C", "1C", ComplexF32[i + 1im * sin(i) for i in 1:n]),
    ("M", "1M", ComplexF64[i + 1im * cos(i) for i in 1:n]),
    ("E2", "2E", Float32[i * k for k in 1:2, i in 1:n]),
    ("I3", "3I", Int16[mod(i + k, 500) for k in 1:3, i in 1:n]),
]
vla(n = N) = [
    ("V", "1PJ", [Int32[i * k for k in 1:(1 + i % 5)] for i in 1:n]),
    ("T", "1PB", [Vector{UInt8}(codeunits("text of row $i")) for i in 1:n]),
    ("W", "1PD", [Float64[k / i for k in 1:(2 + i % 3)] for i in 1:n]),
    ("I", "1J", Int32[7i for i in 1:n]),
]
#  arrays of complex numbers that gzip makes smaller, some too short to be compressed, and a column of no elements, which cfitsio gives no ZCTYPn
vlacomplex(n = 100) = [
    ("C", "1PC", [ComplexF32[complex(k % 3, i % 2) for k in 1:(i % 5 == 0 ? 2 : 20 + i % 3)] for i in 1:n]),
    ("M", "1PM", [ComplexF64[complex(k % 2, i % 3) for k in 1:(10 + i % 4)] for i in 1:n]),
    ("X", "0X", nothing),
    ("S", "16A", ["row$(i)" for i in 1:n]),
]
#  A table whose THEAP leaves a gap before the heap, which cfitsio keeps in the header of the compressed table, where it writes the heap, without counting the gap in PCOUNT. cfitsio does not count the
#  gap in the PCOUNT of a table that it makes with a THEAP either, so the table is written with FITSFiles
function writegap(path, n = N; gap = 1000)
    data = (V = [Int32[i * k for k in 1:(1 + i % 5)] for i in 1:n], I = Int32[7i for i in 1:n])
    table = HDU(Bintable, data; variable = (; V = 'P'), heapoffset = 12n + gap)
    write(path, [HDU(Int16[], missing), table])
end
cases = [
    "default" => (fixed(), ()),
    "tiles" => (fixed(), ("FZTILELN" => 70,)),
    "rice" => (fixed(), ("FZALGOR" => "RICE_1", "FZTILELN" => 60)),
    "gzip1" => (fixed(), ("FZALGOR" => "GZIP_1",)),
    "gzip2" => (fixed(), ("FZALGOR" => "GZIP_2", "FZTILELN" => 80)),
    "mixed" => (fixed(), ("FZALGOR" => "GZIP_1", "FZALG1" => "RICE_1", "FZALG2" => "GZIP_2", "FZALG3" => "RICE_1")),
    "wide" => (wide(), ()),
    "wide_gzip2" => (wide(), ("FZALGOR" => "GZIP_2", "FZTILELN" => 70)),
    "vla" => (vla(), ()),
    "vla_tiles" => (vla(), ("FZTILELN" => 70, "FZALGOR" => "GZIP_1")),
    "vla_complex" => (vlacomplex(), ()),
]
for (name, (columns, keywords)) in cases
    plain = joinpath(dir, name * ".expected.fits")
    try
        writetable(plain, length(columns[1][3]), columns; keywords)
        compresstable(plain, joinpath(dir, name * ".fits"))
        println(rpad(name, 14), filesize(plain), " -> ", filesize(joinpath(dir, name * ".fits")), " bytes")
    catch e
        println(rpad(name, 14), "FAILED: ", first(sprint(showerror, e), 200))
    end
end
writegap(joinpath(dir, "heapgap.expected.fits"))
compresstable(joinpath(dir, "heapgap.expected.fits"), joinpath(dir, "heapgap.fits"))
