# Performance

This page compares the speed of FITSFiles with that of [cfitsio](https://heasarc.gsfc.nasa.gov/fitsio/), the C library of the HEASARC. Compared with cfitsio:

- **Uncompressed reads:** FITSFiles is as fast for images (up to 1.2 times slower), and 1.3 to 1.8 times faster for tables of numbers.
- **Compressed reads:** FITSFiles is 1.4 to 7.3 times slower with 1 thread. With 14 threads it is 1.1 to 2.4 times faster, except for a quantized `Float32` image (2.3 times slower).
- **Writes:** FITSFiles is 2.6 to 8.7 times faster for uncompressed images and tables of numbers, and 2.4 to 5.4 times faster for compressed images with 14 threads (1.2 to 2.3 times slower
  with 1). A table with a column of strings is 5.5 times slower to write.
- **Headers:** FITSFiles is 22 to 53 times slower to read a header of 1000 keywords. It reads all of the headers when it opens a file, so reading a few values of a table is 10 times slower.

## How the times were measured

The times are those of Julia 1.13.5, cfitsio 4.7.0, and an Apple M4 Max, in December 2026, and are the shortest of up to 20 runs of the script
[`benchmark/benchmarks.jl`](https://github.com/JuliaAstro/FITSFiles.jl/blob/main/benchmark/benchmarks.jl). cfitsio is called through [CFITSIO.jl](https://github.com/JuliaAstro/CFITSIO.jl), which is a thin
wrapper of the C functions. Both read the same files, which cfitsio wrote (the header of 1000 keywords was written by FITSFiles), and each writes a new file. The ratio is the time of FITSFiles over that
of cfitsio, so a ratio below 1 means that FITSFiles is faster.

The files are small enough to be in the cache of the operating system, and are not synchronized to the disk, so the times are those of the libraries more than those of the disk. The time that Julia takes to compile a
method, the first time that it is called in a session, is not included. Repeated runs differ by about 10%, and sometimes more, and the times of another machine are different, so run the script to compare:

```bash
julia --project=benchmark -e 'using Pkg; Pkg.instantiate()'
julia --project=benchmark -t 1 benchmark/benchmarks.jl
julia --project=benchmark -t auto benchmark/benchmarks.jl
```

## Uncompressed images

An image of 2048 × 2048 pixels.

| Operation     | FITSFiles (ms) | cfitsio (ms) | Ratio |
|:--------------|---------------:|-------------:|------:|
| read `Int16`    |           0.44 |         0.36 |   1.2 |
| read `Int32`    |           1.05 |         0.92 |   1.1 |
| read `Float32`  |           0.93 |         0.91 |   1.0 |
| write `Int16`   |           0.80 |         3.41 |  0.23 |
| write `Int32`   |           1.77 |         7.36 |  0.24 |
| write `Float32` |           1.74 |         7.29 |  0.24 |

## Binary tables

A table of 10⁶ rows with the columns `Int32`, `Float32`, `Float64`, and `Int16`. cfitsio is called in two ways: with a whole column in each call, and with blocks of the number of rows that
`fits_get_rowsize` recommends, which is the faster.

| Operation                             | FITSFiles (ms) | cfitsio (ms) | Ratio |
|:--------------------------------------|---------------:|-------------:|------:|
| read, cfitsio by column               |            9.7 |         17.6 |  0.55 |
| read, cfitsio by blocks of rows       |            9.7 |         12.1 |  0.80 |
| write, cfitsio by column              |            9.2 |         79.7 |  0.12 |
| write, cfitsio by blocks of rows      |            9.2 |         23.9 |  0.39 |
| first 1000 values of one column       |           0.27 |         0.03 |   9.9 |

The last row is the time to open the file and to read part of it. FITSFiles maps the data (`access = :mapped`), and nearly all of its time is that of opening the file, which reads all of its headers.

A table of 200 000 rows with an 8-character string and an `Int32`:

| Operation | FITSFiles (ms) | cfitsio (ms) | Ratio |
|:----------|---------------:|-------------:|------:|
| read      |            9.7 |          7.1 |   1.4 |
| write     |           57.9 |         10.5 |   5.5 |

The columns of numbers (`UInt8`, `Int16`, `Int32`, `Int64`, `Float32`, and `Float64`, without scaling or `missing` values) of a table of columns are written a block of rows at a time. All of the other fields (strings,
logicals, bits, complex numbers, scaled or `missing` values, variable-length arrays, and the fields of a vector of records) are written one value at a time, which is much slower.

## Headers

A header of 1000 keywords.

| Operation                    | FITSFiles (ms) | cfitsio (ms) | Ratio |
|:-----------------------------|---------------:|-------------:|------:|
| open and read all keywords   |           3.17 |         0.14 |    22 |
| open and read one keyword    |           3.33 |         0.06 |    53 |

FITSFiles parses all of the cards, to values of their types, when a file is opened. cfitsio gives the strings of the cards that are asked for. Most headers have a few hundred cards or less, for which the
difference is a millisecond or so for each HDU. It may matter for a program that reads the headers of very many files.

## Tile-compressed images

An image of 2048 × 2048 pixels, with a row in each tile, which is the default of cfitsio. The `Float32` image is quantized with the defaults of both libraries (a level of 4 and the first subtractive
dither). The compressed files of the two libraries have the same size, to 1% of the size of the image: 32% for `Int16` and 16% for `Float32` with `RICE_1`, and 62% and 63% with `GZIP_1`. cfitsio uses one
thread in all cases.

| Operation              | FITSFiles, 1 thread (ms) | FITSFiles, 14 threads (ms) | cfitsio (ms) | Ratio, 1 thread | Ratio, 14 threads |
|:-----------------------|-------------------------:|---------------------------:|-------------:|----------------:|------------------:|
| read `RICE_1` `Int16`      |                       63 |                         14 |           16 |             3.9 |              0.87 |
| read `RICE_1` `Float32`    |                      141 |                         44 |           19 |             7.3 |               2.3 |
| read `GZIP_1` `Int16`      |                       44 |                         13 |           31 |             1.4 |              0.42 |
| write `RICE_1` `Int16`     |                       37 |                          7 |           16 |             2.3 |              0.41 |
| write `RICE_1` `Float32`   |                      130 |                         20 |          106 |             1.2 |              0.19 |
| write `GZIP_1` `Int16`     |                      148 |                         20 |          111 |             1.3 |              0.19 |

Julia uses one thread unless it is started with more, with the option `-t` (e.g., `julia -t auto`) or the environment variable `JULIA_NUM_THREADS`.
