# Performance

This page compares the speed of FITSFiles with those of [cfitsio](https://heasarc.gsfc.nasa.gov/fitsio/), the C library of the HEASARC, and of
[`astropy.io.fits`](https://docs.astropy.org/en/stable/io/fits/), the FITS reader and writer of Python. In short:

- **Uncompressed reads:** For images FITSFiles is as fast as cfitsio (up to 1.3 times slower), and 1.8 to 3.7 times faster than astropy. For tables of numbers it is 4.7 to 7.2 times faster than
  cfitsio, and 1.2 times faster than astropy. For random groups it is 1.4 times faster than astropy (cfitsio is not compared).
- **Compressed reads:** With 1 thread FITSFiles is 1.4 to 7.3 times slower than cfitsio, and 1.1 to 4.3 times slower than astropy. With 14 threads it is 1.2 to 2.9 times faster than both, except for a
  quantized `Float32` image (2 times slower than cfitsio, and 1.2 times slower than astropy).
- **Writes:** For uncompressed images and tables of numbers FITSFiles is 2.6 to 8.4 times faster than cfitsio, and 1.8 to 3.5 times faster than astropy. For compressed images with 14 threads it is 2.4 to
  8.4 times faster than both. With 1 thread it is 1.2 to 2.2 times slower than cfitsio, and between 1.4 times slower and 1.2 times faster than astropy. A table with a column of strings is written 5.5 times
  slower than with cfitsio, and 1.5 times faster than with astropy. Random groups of values of the type of the file are written 2.2 times faster than with astropy.
- **Headers:** To read a header of 1000 keywords FITSFiles is 23 to 52 times slower than cfitsio. It is 2.3 times faster than astropy to read all of the keywords, and 2.7 times slower to read one.

## How the times were measured

The times are those of Julia 1.13.5, cfitsio 4.7.0, and astropy 8.0.1 (with NumPy 2.5.3 and Python 3.14.7) on an Apple M4 Max, in December 2026, and are the shortest of up to 20 runs of the script
[`benchmark/benchmarks.jl`](https://github.com/JuliaAstro/FITSFiles.jl/blob/main/benchmark/benchmarks.jl). cfitsio is called through [CFITSIO.jl](https://github.com/JuliaAstro/CFITSIO.jl), which is a thin
wrapper of the C functions, and astropy is timed by [`benchmark/astropyfits.py`](https://github.com/JuliaAstro/FITSFiles.jl/blob/main/benchmark/astropyfits.py), which the script runs. All three read the same
files, which cfitsio wrote (the header of 1000 keywords was written by FITSFiles), and each writes a new file.

The three give the same result: all of the data are read into memory, in the byte order of the machine. For this, astropy opens a file with `memmap = False`, and its times include swapping the bytes of the
values, which it would otherwise leave to later operations.

The files are small enough to be in the cache of the operating system, and are not synchronized to the disk, so the times are those of the libraries more than those of the disk. The time that Julia takes to
compile a method, the first time that it is called in a session, and the time to start Python and to import astropy, are not included. Repeated runs differ by about 10%, and sometimes more, and the times of
another machine are different, so run the script to compare. The Python that has astropy is `python3`, or the one of the environment variable `PYTHON`.

```bash
julia --project=benchmark -e 'using Pkg; Pkg.instantiate()'
julia --project=benchmark -t 1 benchmark/benchmarks.jl
julia --project=benchmark -t auto benchmark/benchmarks.jl
```

## Uncompressed images

An image of 2048 × 2048 pixels. The times are in milliseconds.

| Operation       | FITSFiles | cfitsio | astropy |
|:----------------|----------:|--------:|--------:|
| read `Int16`    |      0.45 |    0.35 |    1.68 |
| read `Int32`    |      0.91 |    0.93 |    1.72 |
| read `Float32`  |      0.98 |    0.93 |    1.75 |
| write `Int16`   |      0.88 |    3.65 |    3.12 |
| write `Int32`   |      2.14 |    7.60 |    3.77 |
| write `Float32` |      1.83 |    7.44 |    4.11 |

## Binary tables

A table of 10⁶ rows with the columns `Int32`, `Float32`, `Float64`, and `Int16`. cfitsio is called in two ways: with a whole column in each call, and with blocks of the number of rows that
`fits_get_rowsize` recommends, which is the faster. The times are in milliseconds.

| Operation                       | FITSFiles | cfitsio by column | cfitsio by blocks | astropy |
|:--------------------------------|----------:|------------------:|------------------:|--------:|
| read                            |       2.5 |              18.2 |              11.8 |     3.1 |
| write                           |       9.5 |              80.5 |              24.5 |    18.3 |
| first 1000 values of one column |      0.24 |              0.03 |                   |    0.65 |

The last row is the time to open the file and to read part of it. FITSFiles and astropy map the data (`access = :mapped` of FITSFiles, and the default of astropy). Nearly all of the time of FITSFiles is that of
opening the file, which reads all of its headers.

A table of 200 000 rows with an 8-character string and an `Int32`:

| Operation | FITSFiles | cfitsio | astropy |
|:----------|----------:|--------:|--------:|
| read      |       9.6 |     7.0 |    36.3 |
| write     |      58.2 |    10.6 |    87.9 |

The columns of numbers (`UInt8`, `Int16`, `Int32`, `Int64`, `Float32`, and `Float64`, without scaling or `missing` values) of a table of columns are written a block of rows at a time. All of the other fields (strings,
logicals, bits, complex numbers, scaled or `missing` values, variable-length arrays, and the fields of a vector of records) are written one value at a time, which is much slower.

## Random groups

50 000 groups, each with 2 parameters and an array of 3 × 4 × 8 `Float32` (a file of 20 MB). cfitsio is not compared, because CFITSIO.jl does not wrap its functions for random groups. FITSFiles writes the file that the
others read. The times are in milliseconds, of a run with 1 thread.

| Operation                                          | FITSFiles | astropy |
|:---------------------------------------------------|----------:|--------:|
| read                                               |      2.09 |    2.91 |
| read mapped, and copy the parameters and the array |      2.38 |         |
| write                                              |      2.86 |    6.15 |

Both read the parameters and the array into memory, in the byte order of the machine. The scale and the zero (PSCALn, PZEROn, BSCALE, and BZERO), the offset convention, and BLANK are applied as the values are put in the arrays, so a file of integers with BLANK and a scale takes about 3.5 ms to read (the file above takes 2 to 3 ms), and the records, which are made a block of groups at a time, take 1 to 4 ms. With `access = :mapped` the file is mapped and a slice is read when it is asked for, and copying all of the fields takes about as
long as reading them. The groups are written a block at a time, whether the data are columns or records. The values that are the stored values (the type of the file, BITPIX) are only copied (the file takes about 3 ms to write, and
the records about 5 ms). The values of the scale and the zero (PSCALn, PZEROn, BSCALE, and BZERO), which are checked as they are stored, take about 17 to 20 ms for the groups of this file, and the values of the
offset convention or with BLANK take about 2 to 6 ms. A group that has a value that cannot be stored is written a group at a time, which is the error that names the group.

The code that reads and writes random groups is compiled when the package is (a precompile workload that writes small files of them, of each type of BITPIX, as columns and as records, with a scale, with BLANK, and with the offset
convention, and reads them, from memory and from a file, and mapped, and writes the data that are changed after they are read), so the first read in a session takes about 40 to 120 ms, and a mapped read and copy about 110 to 220 ms, and not
2.5 to 3.2 s for the first read, and 0.2 to 0.5 s for each file of another layout. The first write takes 5 to 15 ms (it took up to 0.4 s for a layout of the data that was not written before, and 0.1 s more for a file), and the data that are read, changed, and written
take 20 to 60 ms (up to 0.4 s). The workload adds about 13 s to the precompilation of the package and about 0.15 s to `using FITSFiles` (0.7 to 0.85 s). The code that it shares with the other types of HDU is compiled too, so the first read of a small image takes 0.27 s (it took 3.8 s).

The code that reads tables is compiled when the package is too (a second workload that writes small binary tables and ASCII tables, of each type of number and of scaled, unsigned, and undefined values, strings, logical values, bits, complex numbers, arrays,
and variable-length arrays, and reads them as columns and as records, with the stored values only, from memory and from a file, and mapped). The first read of a table in a session takes about 25 ms, and not 1.7 s, and the first read of a table of another
layout takes 0 to 7 ms, and not 40 to 750 ms (each type of number, complex numbers, arrays, and ASCII tables were the slowest, at 240 to 750 ms). This workload adds about 17 s to the precompilation of the package (34 s in all, and 38 s with Julia 1.10) and about
0.15 s to `using FITSFiles` (1.0 s). The times are those of one run of a script, with fresh processes and one thread, and are not the output of `benchmark/benchmarks.jl`.

The code that reads tile-compressed images is compiled when the package is too (a third workload that writes small images of each type of number, which are compressed with Rice, gzip and its shuffle, PLIO, and H-compress, and whose floating-point
numbers are quantized, with a dither or not, and have undefined values, and reads them from memory and from a file). The first read of a compressed image in a session takes about 30 ms, and not 1.1 s, and the first read of an image of another type or
compression takes 0 to 13 ms, and not up to 210 ms (PLIO of 16-bit integers, gzip with the shuffle, and gzip of 64-bit integers were the slowest, at 110 to 210 ms; 1 s in all for the 25 files of the script). This workload adds about 5 s to the precompilation of the package (39 s in all, and about
40 s with Julia 1.10) and about 0.05 s to `using FITSFiles` (1.05 s).

The code that reads tile-compressed tables is compiled when the package is too (a fourth workload that writes small tables that have the columns of each type of number, strings, logical values, complex numbers, arrays, and variable-length arrays, which are compressed by
each algorithm, in one tile and in tiles of a few rows, and reads them as columns and as records, from memory and from a file). The first read of a compressed table in a session takes about 36 ms, and not 630 ms, and the first read of a table that has variable-length arrays
takes about 50 ms, and not 230 ms. The first read of a table of another algorithm, a single complex column, or records takes 0 to 1 ms, and not 16 to 155 ms. The records of the columns that are a new combination of names and types still take about 17 ms the first time, which
the types of the user decide, so the workload cannot have compiled them. This workload adds about 4 s to the precompilation of the package (43 s in all, and about 48 s with Julia 1.10) and about 0.02 s to `using FITSFiles` (1.07 s).

The code that makes the world-coordinate systems of the HDUs that are read, and that transforms the pixel coordinates to the world coordinates and back, is compiled when the package is too (a fifth workload that writes and reads small images that have the keywords of each
celestial projection, the frames, the matrices, the SIP distortion, the spectral axes of each type, a cube, a time axis, a linear axis, and an alternative version, and calls the transformations of their WCSs). The first read of an image that has a WCS in a session takes about 46 ms, and
not 1.3 s, and its first transformation to the world coordinates and back takes 0 ms, and not 0.2 s. The first read of each other projection takes 0 ms, and not 30 to 70 ms, and its transformations 0 ms, and not 20 to 40 ms and about 20 ms; the SIP distortion takes 0 to 1 ms, and not
0.5 s, and a CD matrix, a frame of FK5, and a spectral axis of frequency take 0 to 5 ms, and not 0.45 s. The spectral axis of an optical velocity, which has a unit that is parsed, and its algorithm of wavelength still take about 40 and 190 ms (270 ms). The workload adds about 14 s to the
precompilation of the package (57 s in all) and about 0.08 s to `using FITSFiles` (1.15 s).

A table that has columns of different types took 20 to 190 ms to read the first time, which the table workload did not have: its tables have the columns of one type of number, string, logical value, complex number, bits, or array each. It now has eight tables that have both, e.g., a column of numbers and a column of strings, or of a matrix, and the first read of them takes 4 to 11 ms (numbers and strings 171 ms before, numbers and a matrix 161 ms, numbers, a string, and numbers 193 ms, strings and numbers 74 ms, numbers and variable-length arrays 57 ms, numbers and logical values 49 ms, numbers and bits 48 ms, numbers and complex numbers 21 ms). The workload adds about 5 s to the precompilation of the package (62 s in all) and nothing that can be measured to `using FITSFiles` (1.2 s).

The code that reads files that are compressed as a whole is compiled when the package is too (a sixth workload that writes images of each type of number and a table, and reads them from a file that is not compressed, from a gzip file, from memory, and from a stream, and
a file of compress, whose bytes are in the workload). A file that is not compressed takes 20 ms to read the first time, and not 39 ms, and a file that is compressed with gzip or compress takes 18 to 38 ms, as it did before: it has the 13 ms of the first read of an HDU, which is the compilation of a few
methods of Base, e.g., of regular expressions, that this workload did not remove.
The files that are compressed with bzip2, xz, and zip are read by the extensions of the packages that do it, which are not compiled by the workload. The workload adds about 3 s to the precompilation of the package
(about 60 s in all) and nothing that can be measured to `using FITSFiles` (1.2 s).

A remote file is read by the workload too, which did not read it before, since the downloader of `Downloads` keeps a timer for 30 s (its grace period) that the precompilation waits for (it took 40 s more with Julia 1.10, and printed a warning). The workload downloads a file with a downloader whose grace period is 0, which keeps no timer, by the keyword `downloader` of the internal function that downloads a file (`fits` of a URL uses the downloader of `Downloads`, as before). Most of the first read of a remote file is the compilation of `Downloads`, which is 27 ms of the 42 ms of the first read of a `file://` URL: it now takes 22 to 27 ms, the same as a file that is on this computer plus 5 ms, and a file of a local HTTP server takes 20 to 24 ms, and not 45 to 53 ms. The workload adds nothing that can be measured to the precompilation (62 s) and to `using FITSFiles` (1.2 s).

Loading a package that loads TranscodingStreams (CodecZlib, CodecBzip2, CodecXz, ZipArchives, and others) made the first read of any file take about 450 ms longer (a plain image 446 ms, and not 18 ms; a compressed image 430 to 460 ms; a random group 450 to 480 ms; a table that has columns of numbers and of strings about 980 ms), since TranscodingStreams adds methods of `mark`, `reset`, and `show` that change the methods that the code of every read calls, so that it is compiled again the first time. The package has an extension for TranscodingStreams now, whose workload writes images of each type of number and two tables and reads them from a file that is not compressed, a gzip file, memory, and a stream (`FITSFiles.wholeworkload`), so that the compiled code is the extension's, whatever loaded TranscodingStreams. The extensions of CodecBzip2, CodecXz, and ZipArchives, which uncompress the files of bzip2, xz, and zip, have a small workload of their decompression (`FITSFiles.codecworkload`), without which a first read of one of these files takes 35 to 55 ms longer. With any of CodecZlib, CodecBzip2, CodecXz, and ZipArchives loaded, a first read now takes as long as with none (a plain image 29 ms, a compressed image 39 ms, a compressed table 42 ms, random groups 84 ms, a WCS 42 ms, and a table of numbers and strings 39 ms, in the script that measured the 450 ms), and a file of bzip2, xz, or zip 18 to 21 ms (a table 33 to 37 ms). The extension of TranscodingStreams takes about 4.5 s to precompile and the others 3.8 s each, and loading the packages takes as long as before.

## Headers

A header of 1000 keywords. The times are in milliseconds.

| Operation                  | FITSFiles | cfitsio | astropy |
|:---------------------------|----------:|--------:|--------:|
| open and read all keywords |      3.28 |    0.14 |    7.63 |
| open and read one keyword  |      3.23 |    0.06 |    1.19 |

FITSFiles parses all of the cards, to values of their types, when a file is opened. cfitsio gives the strings of the cards that are asked for, and astropy parses the value of a card when it is asked for. Most
headers have a few hundred cards or less, for which the difference from cfitsio is a millisecond or so for each HDU. It may matter for a program that reads the headers of very many files.

## Tile-compressed images

An image of 2048 × 2048 pixels, with a row in each tile, which is the default of cfitsio. The `Float32` image is quantized with a level of 4 and the first subtractive dither, which are the defaults of FITSFiles
and cfitsio, and are given to astropy, whose defaults are others. The compressed files of the three have the same size, to 1% of the size of the image: 32% for `Int16` and 16% for `Float32` with `RICE_1`, and
62% to 63% with `GZIP_1`. cfitsio and astropy use one thread in all cases. The times are in milliseconds.

| Operation                | FITSFiles, 1 thread | FITSFiles, 14 threads | cfitsio | astropy |
|:-------------------------|--------------------:|----------------------:|--------:|--------:|
| read `RICE_1` `Int16`    |                  61 |                    14 |      16 |      25 |
| read `RICE_1` `Float32`  |                 138 |                    39 |      19 |      32 |
| read `GZIP_1` `Int16`    |                  43 |                    13 |      30 |      38 |
| write `RICE_1` `Int16`   |                  37 |                     7 |      17 |      26 |
| write `RICE_1` `Float32` |                 130 |                    22 |     104 |     139 |
| write `GZIP_1` `Int16`   |                 145 |                    20 |     107 |     169 |

Julia uses one thread unless it is started with more, with the option `-t` (e.g., `julia -t auto`) or the environment variable `JULIA_NUM_THREADS`.
