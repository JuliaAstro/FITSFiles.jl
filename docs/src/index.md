# FITSFiles.jl

`FITSFiles.jl` is a Julia implementation of the Flexible Image Transport System (FITS) file IO standard.

A FITS file is a vector of header-data units (HDUs), where the header of an HDU is a vector of
[cards](cards.md), and `fits` reads the file.

The types of HDU, e.g., `Primary`, `Image`, and `Bintable`, are public but not exported, since names such as `Random` and `Table` are also those of other
packages. Import those that you use, or qualify them:

```julia
julia> using FITSFiles, Random

julia> using FITSFiles: Primary, Bintable

julia> hdus = [HDU(Primary), HDU(Bintable, (flux = Float32[1, 2],))];
```

## Standards

The keyword `standard` of `fits`, `read`, `HDU`, and `write` chooses which syntax and behaviour are followed. [Standards](standards.md) describes how they
differ.

- `:cfitsio`, the default, reads and writes as CFITSIO 4.8.0 does, without its crashes, and warns when a file has something else.
- `:fitsv4` follows the FITS Standard 4.0. Reading a file with it logs a warning wherever FITSFiles finds that the file departs from the Standard.
- `:lenient`, for reading only, reads whatever can be read, without warnings.

## Reference

```@autodocs
Modules = [FITSFiles]
Pages = ["FITSFiles.jl", "fitscore.jl", "hdu.jl", "util/verify.jl", "util/scale.jl", "format.jl", "util/lazyarray.jl", "util/scaledarray.jl", "util/mappedarray.jl", "util/display.jl", "field.jl",
         "hdu/primary.jl", "hdu/conform.jl", "hdu/random.jl", "hdu/image.jl", "hdu/table.jl",
         "hdu/bintable.jl", "hdu/zimage.jl", "hdu/ztable.jl", "card/types.jl", "card/numbers.jl",
         "card/constructor.jl", "card/values.jl", "card/parse.jl", "util/units.jl"]
```
