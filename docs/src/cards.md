# Cards

A FITS header is a list of 80-character *cards*, or keyword records. A [`Card`](@ref) holds the
parts of one card, the keyword, the value, the units, and the comment, and the layout that is
needed to write the card as it was read. This page describes the creation, the parsing, and the
modification of cards. The rules are those of the FITS Standard 4.0, Sect. 4, and of the ESO
HIERARCH convention.

The examples use the following definitions, where `show_` prints the 80-character image of a card
without the trailing spaces.

```@meta
DocTestSetup = quote
    using FITSFiles, Unitful
    ENV["UNITFUL_FANCY_EXPONENTS"] = "true"  # platform dependent default
    import FITSFiles: setvalue!, joincards
    show_(card) = println(rstrip(repr(card)))
end
```

## Creating a card

A card is created from a keyword, a value, and a comment, which are all optional.

```jldoctest cards
julia> card = Card("EXPTIME", 1200.0, "exposure time");

julia> show_(card)
EXPTIME =               1200.0 / exposure time

julia> card.key, card.value, card.units, card.comment
("EXPTIME", 1200.0, nothing, "exposure time")

julia> typeof(card)
Card{Value{Float64}}
```

The type of the card is the kind of the card, `Value`, `Hierarch`,
`Comment`, `History`, `Continue`, `End`, or `Invalid`, and
for a value the type of the value.

| Value                                             | Card                     |
|:--------------------------------------------------|:-------------------------|
| `missing`, or none                                | an undefined value       |
| `true`, `false`                                   | a logical                |
| `Integer`                                         | an integer               |
| `AbstractFloat`                                   | a real number            |
| `Complex` of integers or of floats                | a complex number         |
| `AbstractString`                                  | a string                 |

```jldoctest cards
julia> show_(Card("NAXIS", 2))
NAXIS   =                    2

julia> show_(Card("OBJECT", "NGC 1275", "target"))
OBJECT  = 'NGC 1275'           / target

julia> show_(Card("FLAG", true))
FLAG    =                    T

julia> show_(Card("Z", 1.5 + 2.5im))
Z       = (1.5, 2.5)

julia> show_(Card("EMPTY"))
EMPTY   =
```

Other values, e.g., a `Rational` or `Complex{Bool}`, are an `ArgumentError`, and a number that is
not finite is a `DomainError`, since the FITS Standard has no such values. The text of a string
and of a comment is the printable ASCII characters, 32 to 126.

A keyword is converted to upper case. A keyword with the characters `A`-`Z`, `0`-`9`, `-`, and `_`
and at most 8 characters is a regular keyword. A longer keyword is a [HIERARCH](#HIERARCH-keywords)
keyword.

## Keyword arguments

The keyword arguments of `Card` format the card. The word keyword also means the name of a card,
so a keyword argument is called a keyword here only if it is clear. The arguments are the layout
of the card, and the layout of a card that is parsed is read from the image.

| Keyword    | Default | Function                                                                                   |
|:-----------|:--------|:-------------------------------------------------------------------------------------------|
| `fixed`    | `true`  | Use the fixed format, where a number ends at byte 30 and a string begins at byte 11. The free format has the value anywhere after byte 10. The mandatory keywords are always in fixed format. See [Fixed and free format](#Fixed-and-free-format). |
| `slash`    | `32`    | The index, in bytes, of the comment separator `/`. A value that passes the index moves the separator and the comment to the right, and a separator at the end of the card has no comment, unless `truncate = false`, where the comment is continued at index 32. A number in fixed format ends at byte 30, so its separator is at byte 32 or later. |
| `lpad`     | `1`     | The least number of spaces between the value and the comment separator.                    |
| `rpad`     | `1`     | The number of spaces between the comment separator and the units or the comment.           |
| `upad`     | `1`     | The number of spaces between the units and the comment.                                    |
| `truncate` | `true`  | Truncate a comment that is longer than the space at the end of the card. If `false`, the comment of a string is continued on `CONTINUE` cards, and a comment of another value, and units, that do not fit are an `ArgumentError`. See [Long strings](#Long-strings). |
| `splitat`  | `' '`   | Split a long string and its comment after the last character `splitat` that fits, or at any character if `nothing`. See [Long strings](#Long-strings). |
| `append`   | `false` | Append an ampersand to the string, which marks that a `CONTINUE` card continues the string. A string that is too long for a card has the ampersand without the keyword. |
| `warn`     | `true`  | Warn when a keyword with more than 8 characters creates a [HIERARCH](#HIERARCH-keywords) card. |

```jldoctest cards
julia> show_(Card("KEY", 1, "comment"))
KEY     =                    1 / comment

julia> show_(Card("KEY", 1, "comment"; slash = 20, lpad = 0, rpad = 3))
KEY     =                    1/   comment

julia> show_(Card("KEY", 1, "comment"; fixed = false))
KEY     = 1                    / comment

julia> show_(Card("KEY", "abc", "comment"; append = true))
KEY     = 'abc&'               / comment
```

`setvalue!` has the same keyword arguments, except `warn`, and the default of a layout keyword
argument is the layout of the card, see [Changing the value](#Changing-the-value). The function
`parse` has the keywords `standard`, see [Standards of a card](#Standards-of-a-card), and
`units`, which reads the units from the comment if `true`, see
[Parsing an image](#Parsing-an-image).

## Units

A `Quantity` is not a type of value. The units of a quantity are not part of the value, so a
`Quantity` that is given in place of a number is split into its number and its units, and the
type of the card is the type of the number, e.g., the type of a card with `1200.0u"s"` is
`Card{Value{Float64}}`. The units are read from the comment when a card is parsed, where the
units are in square brackets at the beginning of the comment (Sect. 4.3.2), and they are read in
the same way from the comment of a number that is given to `Card`: the unit string is removed
from the comment and is the units of the card, as if the number were a `Quantity`.

```jldoctest cards
julia> card = Card("EXPTIME", 1200.0u"s", "exposure time");

julia> show_(card)
EXPTIME =               1200.0 / [s] exposure time

julia> card.value, card.units
(1200.0, s)

julia> units(card)
s

julia> show_(Card("RATE", 3.5f0u"km/s", "velocity"))
RATE    =                  3.5 / [km s-1] velocity

julia> card = Card("RATE", 3.5f0, "[km/s] velocity"); card.units, card.comment
(km s⁻¹, "velocity")

julia> show_(card)
RATE    =                  3.5 / [km/s] velocity

julia> card = Card("RATE", 3.5f0, "[foo] velocity"); card.units, card.comment
(nothing, "[foo] velocity")
```

The style of the unit string of the comment is written again, e.g., `[km/s]`, and a `Quantity`
is written in the default style. The comment of a string or a logical, of a mandatory keyword,
and of a number with a `Quantity`, is not units, and text that is not a unit string or a scale
factor remains in the comment.

The units are written as the strings of the FITS Standard (Sect. 4.3), by `formunit`, and are
read by `parseunit`. All the units of Tables 3 and 4 of the Standard are read, with the prefixes of
Table 5 for the units that take them, e.g., `a`, the Julian year, `Ma`, `R`, the rayleigh, `mag`,
`D`, the debye, and `Sun`. A unit with a scale factor, e.g., `10**3 m`, or without a name in the
Standard, remains in the comment. The units of a card are
not read if the keyword `units = false` is given to `parse`.

A card is written with the units string that it was read or made with, so that a file is written
as it was read, e.g., `[a]` is not written as `[yr]`, nor `[photon]` as `[ph]`. Units that are
changed, or are those of a `Quantity`, are written with their names.

Other names of units, e.g., those of other programs, are read after they are registered with
[`FITSFiles.register!`](@ref), which gives each name its units string of the Standard:

```julia
julia> FITSFiles.register!("Degrees" => "deg", "SEC" => "s")

julia> FITSFiles.parseunit("Degrees/SEC")
° s⁻¹

julia> card = Card("RATE", 3.5f0, "[Degrees/SEC] slew"); card.units, card.comment
(° s⁻¹, "slew")
```

A registered name is not a unit of the Standard, so it is still a warning in BUNIT and TUNITn.

The common and natural logarithms of a unit, `log(x)` and `ln(x)` of Table 6, are logarithmic
units of Unitful whose reference is `x`, e.g., 2.5 `[log(Hz)]` is 2.5 dex relative to 1 Hz,
i.e., 10^2.5 Hz, which `Unitful.linear` gives.

```julia
julia> card = Card("FREQ", 2.5, "[log(Hz)] frequency");

julia> Unitful.linear(card.value * card.units)
316.22776601683796 Hz
```

A logarithm is the whole of a unit string, e.g., `log(m)/s` is not a unit, and `exp(x)`, which
is a units string of the Standard, has no unit, so it remains in the comment.

### DynamicQuantities

The units of a card are [Unitful.jl](https://github.com/PainterQubits/Unitful.jl) units by
default. The units can be [DynamicQuantities.jl](https://github.com/SymbolicML/DynamicQuantities.jl)
units instead, by the package extension `DynamicQuantitiesExt`, which is loaded when
DynamicQuantities is loaded. It needs Julia 1.10 or later. The unit strings of the FITS Standard
are the same for both packages. The examples are not run when the documentation is built, since
DynamicQuantities is not a dependency of FITSFiles. DynamicQuantities has no logarithmic units, so
`log(x)` and `ln(x)` remain in the comment.

#### Reading units

The keyword `units` of `parse(Card, ...)`, and of `read` for a `Card` or an `HDU`, is `true`
for Unitful (the default), `false` for no units, or the module `DynamicQuantities`.

```julia
julia> using FITSFiles, DynamicQuantities

julia> image = rpad("RATE    =                  3.5 / [km/s] velocity", 80);

julia> card = parse(Card, image; units = DynamicQuantities);

julia> card.value, card.units, card.comment
(3.5f0, 1.0 s⁻¹ km, "velocity")

julia> units(card)
1.0 s⁻¹ km

julia> card.value * units(card)
3.5 s⁻¹ km

julia> hdu = read(io, HDU; units = DynamicQuantities);   # the units of every number of the header
```

A unit is a `Quantity` with the value one and symbolic dimensions, e.g., `km/s` has the
symbols `km` and `s`, so the unit string of a card is written again from the symbols. The
rules of the units of a card are those above: the units are in square
brackets at the beginning of the comment of a number, a mandatory keyword has no units, and text
that is not a unit string remains in the comment.

#### Writing units

A `Quantity` that is given in place of a number is split into its number and its units,
as for Unitful.

```julia
julia> card = Card("RATE", 3.5 * DynamicQuantities.sym_uparse("km/s"), "velocity");

julia> println(card)
RATE    =                  3.5 / [km s-1] velocity

julia> card.units
1.0 s⁻¹ km
```

A quantity must have symbolic dimensions, e.g., from `sym_uparse` or `us"..."`. A quantity
that is expanded to the base units, e.g., by `uexpand`, has no symbols, so it has no FITS name
and is an `ArgumentError`.

#### Parsing and formatting units

```julia
julia> using FITSFiles: parseunit, formunit

julia> parseunit(DynamicQuantities, "solMass/pc3")
1.0 pc⁻³ solMass

julia> unit = parseunit(DynamicQuantities, "erg/(cm2 s)");

julia> formunit(unit), formunit(unit, " /d")
("erg s-1 cm-2", "erg/s/cm2")

julia> parseunit(DynamicQuantities, "10**3 m")      # a scale factor is a quantity and not a unit
1000.0 m

julia> parseunit(DynamicQuantities, "foo") === nothing
true
```

#### Differences from Unitful

- DynamicQuantities orders the units by its own symbol order, not by the order of the string,
  so `kg m2 s-2` is written as `m2 kg s-2`.
- A unit that DynamicQuantities does not have is registered when the package is loaded, e.g.,
  the units of Table 4 of the Standard such as `solMass`, `Ry`, `lm`, `barn`, `D`, `R`, and the
  units of counting (`pix`, `ct`, `ph`, `adu`, `beam`, `chan`, `bin`, `voxel`, `bit`, `byte`,
  `mag`, `Sun`). A prefixed unit, e.g., `kyr` or `uJy`, is registered the first time it is read.
  The units of counting have no dimension, but the symbols keep them apart, e.g., `ct` and `ph`.
- The constants of DynamicQuantities that are units of the Standard, i.e., `pc`, `au`, `ly`, and
  `u`, and the gauss `G`, which DynamicQuantities calls `Gauss`, are read and written as the FITS
  names. `a`, the Julia year, is `yr`.
- The registration uses `DynamicQuantities.update_all_values`, which is not public, so a
  future release of DynamicQuantities may change it.

### Units of AIPS

UVFITS and FITS-IDI files have units in BUNIT and TUNITn that are written as AIPS writes them, which are
not units strings of the Standard. With `standard = :cfitsio`, the default, these are read without a warning
and written without an error, and need not be registered:

`JY`, `UNCALIB`, `SECONDS`, `DAYS`, `SEC/SEC`, `HZ`, `HZ/SEC`, `DEGREES`, `DEG/DAY`, `M/SEC`, `METERS`,
`METERS/SEC`, `CM`, `ARCSEC`, `TURNS`, `CENTIGRADE`, `MILLIBARS`, `Kelvin/Jy`, and `RAD/METER**2`.

The names are case-sensitive, and are the whole of the value. With `standard = :fitsv4` they are a warning
when read and an error when written.

They are registered for `standard = :cfitsio`, so they are units too in the comments of cards, in CUNITn, and
for `parseunit`:

```jldoctest
julia> FITSFiles.parseunit("DEGREES")
°

julia> card = Card("RATE", 3.5f0, "[M/SEC] drift"); card.units, card.comment
(m s⁻¹, "drift")
```

`UNCALIB`, `TURNS`, and `CENTIGRADE` are no unit of the Standard, and `MILLIBARS` is a scale factor of
`Pa`, so they remain in the comment of a card. A card is written with the name that it was read or made with.

`Card` and `parseunit` have no keyword `standard`: it is that of the HDU. A file that is read with
`standard = :fitsv4` has these names in the comments of its cards, and a card that is made on its own has
their units. A name that is registered with [`FITSFiles.register!`](@ref) comes before one of AIPS.

## Fixed and free format

The values of a card are in fixed format by default, where a number ends at byte 30 and a string
begins at byte 11. A number has at most 20 characters in fixed format, so a `Float64` that has
more characters is written with fewer digits of the mantissa. The free format has no such limit.

```jldoctest cards
julia> show_(Card("EXPTIME", 1200.0, "exposure time"; fixed = false))
EXPTIME = 1200.0               / exposure time

julia> show_(Card("DELTA", 1.2345678901234567e-100))
DELTA   = 1.2345678901234D-100

julia> show_(Card("DELTA", 1.2345678901234567e-100; fixed = false))
DELTA   = 1.2345678901234567D-100
```

The mandatory keywords `SIMPLE`, `XTENSION`, `BITPIX`, `NAXIS`, `NAXIS`*n*, `PCOUNT`, `GCOUNT`,
and `END` are always in fixed format and have no units.

The position of the comment is the keyword `slash`, the byte of the comment separator, which is
32 by default, and `lpad`, `rpad`, and `upad` are the numbers of spaces before and after the
separator and after the units. A comment that is longer than the space at the end of the card is
truncated, and the comment of the card is the truncated comment, unless `truncate = false`, which
is an `ArgumentError`.

```jldoctest cards
julia> show_(Card("EXPTIME", 1200.0, "exposure time"; slash = 40))
EXPTIME =               1200.0         / exposure time

julia> Card("A", 1, repeat("x", 100)).comment |> length
47

julia> Card("A", 1, repeat("x", 100); truncate = false)
ERROR: ArgumentError: Comment does not fit on the card.
[...]
```

## Commentary cards

A `COMMENT`, a `HISTORY`, and a blank keyword have no value indicator and only text.

```jldoctest cards
julia> show_(Card("COMMENT", "A comment"))
COMMENT A comment

julia> show_(Card("HISTORY", "processed"))
HISTORY processed

julia> card = Card("COMMENT", "A comment"); card.value
"A comment"
```

## HIERARCH keywords

A keyword that is longer than 8 characters is a HIERARCH keyword, where the tokens of the
keyword follow `HIERARCH`. A warning is given, unless `warn = false`. The key of the card is the
tokens.

```jldoctest cards
julia> card = Card("HIERARCH", "ESO TEL FOCU SCALE", 1.489, "(deg/m) Focus");

julia> show_(card)
HIERARCH ESO TEL FOCU SCALE = 1.489 / (deg/m) Focus

julia> card.key, typeof(card)
("ESO TEL FOCU SCALE", Card{Hierarch{Float64}})

julia> show_(Card("LONGKEYWORD", 1.5; warn = false))
HIERARCH LONGKEYWORD = 1.5
```

The tokens of the convention have the characters of a keyword (`A-Z`, `0-9`, `-`, and `_`), and are made upper case, and a HIERARCH card is in free format. A card
without a value, e.g., `HIERARCH some text`, is commentary text.

Other readers, e.g., CFITSIO and astropy, accept any printable ASCII character but the equals sign in the tokens, and so do the reading and the making of a card: such a
keyword keeps its case, and a lookup is without regard to case. Such a keyword does not follow the convention, so with `standard = :fitsv4` reading a header that has one, and
making an HDU that has one, are warnings, and writing it is an error, unless `strict = false` is given to `write`, or it is written with `standard = :cfitsio`.

```jldoctest cards; filter = r"└ @ FITSFiles .*"
julia> card = parse(Card, rpad("HIERARCH key.subkey = 'value' / dotted key", 80));

julia> card.key, card.value
("key.subkey", "value")

julia> show_(Card("HIERARCH", "eso.det gain", 2.5, ""))
HIERARCH eso.det gain = 2.5

julia> hdu = HDU(Int16[1 2; 3 4], Card{<:Any}[Card("HIERARCH", "key.subkey", 1, "")]; standard = :fitsv4);
┌ Warning: The HIERARCH keyword "key.subkey" has other characters than A-Z, 0-9, - and _, which the convention does not allow with standard = :fitsv4.
└ @ FITSFiles src/hdu.jl

julia> write(IOBuffer(), hdu)
ERROR: ArgumentError: The HIERARCH keyword "key.subkey" has other characters than A-Z, 0-9, - and _, which the convention does not allow with standard = :fitsv4. Use strict = false to write it as it is.
[...]

julia> write(IOBuffer(), hdu; standard = :cfitsio);
```

## Long strings

A string of at most 68 characters, with the doubled single quotes, is on one card, and is not
split. A string that passes the comment separator moves the separator and the comment to the right,
and the comment is truncated if it does not fit on the card, unless `truncate = false`, where the
comment is continued on `CONTINUE` cards.

```jldoctest cards
julia> show_(Card("DATE-OBS", "2020-01-01T00:00:00.000", "observation date"))
DATE-OBS= '2020-01-01T00:00:00.000' / observation date

julia> card = Card("KEY", repeat("x", 60), "a comment that is truncated"); card.comment
"a com"

julia> cards = Card("KEY", repeat("x", 60), "a comment that is continued"; truncate = false);

julia> foreach(show_, cards)
KEY     = 'xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx&' / a
CONTINUE  ''                   / comment that is continued
```

The spaces at the ends of a comment are not significant, so they are not part of the comment of a
card. The comments of the cards of a long string are joined by `joincards` with a space, unless a
comment ends with a space.

A string that does not fit on one card is split into the cards of a long string, a card and
the `CONTINUE` cards (Sect. 4.2.1.2), which are returned as a vector. Every card but the last
ends with an ampersand. The string is split at the comment separator, or at the end of the card if
there is no comment. A string is split after the last space that fits, unless the keyword
`splitat = nothing` is given, where it is split at any character, or the keyword `splitat` is
another character.

```jldoctest cards
julia> cards = Card("LONGSTR", repeat("This is a long string value. ", 5), "comment");

julia> foreach(show_, cards)
LONGSTR = 'This is a long &'   / comment
CONTINUE  'string value. &'
CONTINUE  'This is a long &'
CONTINUE  'string value. &'
CONTINUE  'This is a long &'
CONTINUE  'string value. &'
CONTINUE  'This is a long &'
CONTINUE  'string value. &'
CONTINUE  'This is a long &'
CONTINUE  'string value. '
```

The comment is split in the same way. A list of cards is joined into the value of the card by
`joincards`.

```jldoctest cards
julia> joincards(cards).value
"This is a long string value. This is a long string value. This is a long string value. This is a long string value. This is a long string value. "
```

## Parsing an image

`parse(Card, image)` creates a card from an 80-character image. The type of the card follows the
image: a value, a HIERARCH keyword, commentary text, a CONTINUE card, an END card, or an invalid
record.

```jldoctest cards
julia> image = rpad("EXPTIME = 1200. / [s] exposure time in seconds", 80);

julia> card = parse(Card, image);

julia> card.key, card.value, card.units, card.comment
("EXPTIME", 1200.0f0, s, "exposure time in seconds")

julia> repr(card) == image
true

julia> typeof(parse(Card, rpad("COMMENT some text", 80)))
Card{Comment}

julia> typeof(parse(Card, rpad("END", 80)))
Card{End}
```

The type of a number is the smallest type that holds the number, and a floating-point number is
a `Float32` only if no precision is lost, i.e., the `Float32` is exactly the `Float64` of its
text, e.g., `0.5` is a `Float32`, but `0.1` and `266.4` are a `Float64`. An integer is an `Int64`,
an `Int128`, or a `BigInt`.

A record with a malformed value is an `Invalid` card, which keeps the text of the record
and is written as it was read. Only a record that is not a value, e.g., a keyword without an
equals sign, is commentary text.

```jldoctest cards
julia> card = parse(Card, rpad("KEY     = 1 2 3", 80); standard = :lenient);

julia> typeof(card), card.key
(Card{Invalid}, "KEY")

julia> typeof(parse(Card, rpad("HIERARCH ESO A = 1 2 3", 80); standard = :lenient))
Card{Invalid}

julia> typeof(parse(Card, rpad("HIERARCH some text", 80)))
Card{Comment}
```

### Standards of a card

A card is read with the first of three syntaxes that reads it, which is its field `standard`:

- `:fitsv4`, that of the FITS Standard 4.0 (Sects. 4.1 and 4.2),
- `:cfitsio`, what CFITSIO reads, but not what it reads as a wrong value,
- `:lenient`, whatever can be understood.

The keyword `standard` of `parse` and `Card` (`:cfitsio` by default) is the syntax that the card is to have, and a card that does not have it is a warning, except with
`:lenient`. Where the syntaxes give a record different meanings, the keyword decides:

| Record | `:fitsv4` | `:cfitsio` | `:lenient` |
|:--|:--|:--|:--|
| `KEY     =1` | commentary | `KEY` is 1 | `KEY` is 1 |
| `KEY=1` | invalid | commentary | `KEY` is 1 |
| `key     = 1`, `KE.Y    = 1`, `LONGKEYWORD = 1` | invalid or commentary | a value | a value |
| ` KEY    = 1`, `hierarch eso det = 1` | invalid | invalid | a value |
| `KE Y    = 1` | invalid | invalid | commentary |
| `comment = 1` | invalid | commentary | commentary |
| `HIERARCHD = 1` | commentary | `HIERARCHD` is 1 | `HIERARCHD` is 1 |
| `DATE` and a control character, `= 1` | invalid | a value, but not of `DATE` | `DATE` is 1 |
| `DÉTE    = 1` | invalid | `DÉTE` is 1 | `DÉTE` is 1 |
| A NUL in the keyword field, or a byte that is not printable ASCII after the eighth of a name | invalid or commentary | not read | a value |

A tab in the keyword field, up to the equals sign, is read as a space, with a warning with `:fitsv4` and `:cfitsio`.

The value field also has a syntax for each standard:

| Value field | `:fitsv4` | `:cfitsio` | `:lenient` |
|:--|:--|:--|:--|
| `1 text`, `'abc' text`, i.e., a comment without a slash | invalid | a value and a comment | a value and a comment |
| `TRUE`, `FALSE` | invalid | a logical | a logical |
| `t`, `true` | invalid | invalid | a logical |
| `1.5e2`, `1.5d2`, `(1.5d0, 2)`, a tab before or after a number | invalid | a number | a number |
| A tab or a control character in a comment or a string | invalid | a value | a value |
| `1 000`, `1.5 E2`, `+ 1`, `'a'b'` | invalid | invalid | invalid |

A card is written as it was read. A comment without a slash follows one when the card is changed. CFITSIO reads no number with a lower case `d` or a tab
after it, so a scale, a zero, or an undefined value of the data that is written in one of these forms is not used with `:cfitsio`.

The other bytes of a keyword field that are not printable ASCII (Sect. 3.2), i.e., control characters and bytes that are not ASCII, are part of the name to CFITSIO.
So with `:cfitsio` they are part of the name, with a warning, and `:lenient` reads a control character as a space. CFITSIO ends a card at a NUL, and refuses a header
that has such a byte after the eighth of a name, so `:cfitsio` does not read such a card. A header that has a card with such a byte in a keyword field, other than a
tab, is written only with `strict = false`. The keyword, string, and comment of a parsed card have the characters of its record that are not ASCII if their bytes are
UTF-8, and otherwise a `?` for each such byte. Either way, the card is written with the bytes that were read.

A name that begins with `CONTINUE`, e.g., `continue_x`, is commentary when it is written as `CONTINUE_X= 2`, so a card of such a name whose value is changed is written
as a HIERARCH card.

```jldoctest cards
julia> card = parse(Card, rpad("key     = 1", 80));

julia> card.key, card.value, card.standard
("KEY", 1, :cfitsio)

julia> card = parse(Card, rpad("KEY=1", 80); standard = :lenient);

julia> card.value, card.standard
(1, :lenient)
```

With `standard = :fitsv4`, only the syntax of the FITS Standard is read. The Standard allows an upper case `E` or `D` for the
exponent, so a number with a lower case letter is read with the syntax of CFITSIO only.

```jldoctest cards
julia> typeof(parse(Card, rpad("HIERARCH ESO A = 1.5E3", 80); standard = :fitsv4))
Card{Hierarch{Float32}}

julia> card = parse(Card, rpad("KEY     = 1.5e3", 80));

julia> card.value
1500.0f0

julia> show_(card)
KEY     = 1.5e3
```

A CONTINUE card continues a string only if the card before it is a string that ends with an
ampersand, so the card before it is given to `parse`. A CONTINUE card that does not continue a
string, and a CONTINUE record without spaces in bytes 9 and 10 or without a string, is commentary.

```jldoctest cards
julia> images = [rpad("LONGSTR = 'This is a long &' / comment", 80), rpad("CONTINUE  'string value.'", 80)];

julia> cards = Card{<:Any}[]; previous = nothing;

julia> for image in images
           card = parse(Card, image, previous)
           push!(cards, card)
           previous = card
       end

julia> typeof.(cards)
2-element Vector{DataType}:
 Card{Value{String}}
 Card{Continue}

julia> joincards(cards).value
"This is a long string value."

julia> typeof(parse(Card, rpad("CONTINUE  'orphan'", 80), nothing))
Card{Comment}
```

## Reading and writing a card

A card is written as it was read, and the image of a parsed card is the image that was read,
including the form of the numbers, e.g., `.5` or `56.53E+13`, the position of the values, the units,
and the comment. Trailing spaces of a string are not significant, and are restored in the written
card.

## Changing the value

`setvalue!` returns the card with a new value, and the units, format, and comment of the card.
The new value may have another type. A number keeps the format of the old number, e.g., the
digits and the exponent letter, only if the number is written with that format without a loss
of digits. A number without units has the units of the card.

```jldoctest cards
julia> card = Card("EXPTIME", 1200.0, "exposure time");

julia> show_(setvalue!(card, 1500.0))
EXPTIME =               1500.0 / exposure time

julia> show_(setvalue!(card, 1500.0u"s"))
EXPTIME =               1500.0 / [s] exposure time

julia> show_(setvalue!(Card("N", 1, "c"), "text"))
N       = 'text'               / c

julia> card = parse(Card, rpad("KEY     = 1.50 / c", 80));

julia> show_(setvalue!(card, 2.5))
KEY     = 2.50 / c

julia> show_(setvalue!(card, 2.567))
KEY     = 2.567 / c
```

A string that does not fit is split into the cards of a long string, as by `Card`. The value of
a commentary card is a string or `missing`, and an END card has no value, otherwise an
`ArgumentError` is raised.

The keywords of `setvalue!` are the keywords of `Card` that format the card, and the default of
a layout keyword is the layout of the card, so the new card is formatted as the card was.

| Keyword                 | Default                                                                  |
|:------------------------|:-------------------------------------------------------------------------|
| `fixed`                 | the format of the card, fixed or free                                    |
| `slash`                 | the index of the comment separator of the card, and for the cards of a long string the index 32 or more |
| `lpad`                  | 0 if the separator follows the value of the card directly, otherwise 1   |
| `rpad`                  | the number of spaces after the separator of the card, or 1               |
| `upad`                  | the number of spaces after the units of the card, or 1                   |
| `append`                | `false`                                                                  |
| `truncate`              | `true`, as in `Card`                                                     |
| `splitat`               | `' '`, as in `Card`                                                      |

A keyword formats the card again, even if the value is the same, and a keyword creates the same
card as the constructor of a card with the keyword.

```jldoctest cards
julia> card = parse(Card, rpad("KEY     = 1.5/ c", 80));

julia> show_(setvalue!(card, 2.5))
KEY     = 2.5/ c

julia> show_(setvalue!(card, 2.5; lpad = 3))
KEY     = 2.5   / c

julia> show_(setvalue!(card, 2.5; slash = 20))
KEY     = 2.5      / c

julia> show_(setvalue!(card, 2.5; fixed = true))
KEY     =                  2.5/ c
```

A list of cards in a header is changed by `setvalue!(cards, key,
value)` and by `cards[key] = value`, which also replace the CONTINUE cards of the old value.

## A list of cards

A header is a vector of cards, and the cards with a keyword are found by the keyword, without regard
to the case.

```jldoctest cards
julia> cards = Card{<:Any}[Card("BITPIX", 16), Card("BZERO", 1.5), Card("OBJECT", "NGC 1275"),
                           Card("HISTORY", "first step"), Card("HISTORY", "second step")];

julia> cards["bitpix"], get(cards, "NOPE", 0), haskey(cards, "OBJECT")
(16, 0, true)

julia> get(cards, ["BITPIX", "BZERO", "NOPE"], [0, 0, "default"])
(16, 1.5, "default")

julia> FITSFiles.getall(cards, "HISTORY")
2-element Vector{String}:
 "first step"
 "second step"

julia> findall("HISTORY", cards)
2-element Vector{Int64}:
 4
 5
```

The value of a card is the first card with the keyword, for `getindex`, `get`, and `haskey`, and
`findfirst` is the index of the first card. With a list of keys, `get` is the tuple of the values of
the first cards, where the types of the values are the types of the cards and not of the defaults.
`findall` and `getall` are the indexes and the values of all the cards with a keyword, e.g., the
`COMMENT` and `HISTORY` cards. The value of a continued string is the joined string, and
`setvalue!(cards, key, value)` replaces the card and the `CONTINUE` cards of the old string.

## Comparing and copying

Two cards are equal if their images are equal, so a card is equal to the card that is parsed
from its image, and equal cards have the same hash. A copy has its own format, so the copy can
be changed without changing the card.

```jldoctest cards
julia> a, b = Card("A", 1, "c"), Card("A", 1, "c");

julia> a == b, hash(a) == hash(b), copy(a) == a, copy(a) === a
(true, true, true, false)

julia> parse(Card, repr(a)) == a
true
```

A card is a scalar in a broadcast, e.g., `cards .== a`.

## Errors

| Error                                         | Cause                                                              |
|:----------------------------------------------|:-------------------------------------------------------------------|
| `ArgumentError`                               | a keyword, a string, or a comment with characters that are not allowed |
| `ArgumentError`                               | a value of a type that cannot be written                           |
| `ArgumentError`                               | a string value for a number, or a value that is not a string for a commentary or CONTINUE card |
| `ArgumentError`                               | a comment, units, or a HIERARCH keyword and value that do not fit on the card |
| `DomainError`                                 | a number that is not finite                                        |

Reading an image never raises an error. A record that is not valid is an `Invalid` card.

```@meta
DocTestSetup = nothing
```
