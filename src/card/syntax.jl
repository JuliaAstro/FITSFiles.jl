####    Card type    ####

const CARDLENGTH::Int = 80
const KEYLENGTH::Int = 8
const TOKENLEN::Int = 10
const FIXEDINDEX::Int = 20  # from end of value token
const HIERINDEX::Int = 0
const SEPARATOR::Int = 32  # index of the comment separator of a card that is made
const PADDING::Int = 1     # spaces beside the separator and after the units of a card that is made
const MINSTRING::Int = 8   # the fewest characters of the value of XTENSION

const EQUAL_TOKEN::String = "= "

#  The standards of a card, and that of a card that none of them reads
const FITSV4 = :fitsv4
const CFITSIO = :cfitsio
const LENIENT = :lenient
const UNREAD = :invalid

#  The characters of a card. Those of a header are printable (Sect. 3.2), and MASK stands for a byte that is not ASCII
const SPACE = ' '
const TAB = '\t'
const NUL = '\0'
const EQUALS = '='
const QUOTE = '\''
const QUOTES = "''"  # a quote in a string
const AMPERSAND = '&'
const SLASH = '/'
const UNITOPEN = '['
const UNITCLOSE = ']'
const MASK = '?'
const PRINTABLE = SPACE:'~'

const PRINTABLEBYTES = UInt8(first(PRINTABLE)):UInt8(last(PRINTABLE))
const LOWERBYTES = UInt8('a'):UInt8('z')
const UPPERBYTES = UInt8('A'):UInt8('Z')
const CASEGAP = first(LOWERBYTES) - first(UPPERBYTES)
const HIGHBYTE = 0x80  # the first byte that is not ASCII
const SPACEBYTE = UInt8(SPACE)
const MASKBYTE = UInt8(MASK)
const QUOTEBYTE = UInt8(QUOTE)
const FILLERS = (SPACEBYTE, MASKBYTE)  # what the writers put where a byte is not given by the fields

#  The fields of a CardFormat, whose columns have a bit each
const FIXED = true
const TEXTSTART = 1  # the vbeg of the text of commentary
const FIRSTCOLUMN = Int8(1)
const STANDARDEQUALS = Int8(0)
const ONECOLUMN = UInt128(1)
const NOLETTERS = UInt128(0)
const KEYCOLUMNS = (ONECOLUMN << KEYLENGTH) - ONECOLUMN
const INDEXFIELDS = (:vbeg, :vend, :ampr, :slsh, :ubeg, :uend, :cbeg, :cend)

#  The characters of the text of a number, and of a complex number
const PLUS = '+'
const POINT = '.'
const ZERO = '0'
const OPENPAREN = '('
const CLOSEPAREN = ')'
const COMMASPACE = ", "
#  The exponent letters (Sect. 4.2.4), and those that Julia writes, of a Float32 and of another float
const EXPONENT = 'E'
const DEXPONENT = 'D'
const FLOAT32EXPONENT = 'f'
const FLOATEXPONENT = 'e'
const UPPEREXPONENT = (FLOAT32EXPONENT => EXPONENT, FLOATEXPONENT => EXPONENT)
#  The conversions of a printf format, and the tag of the format of a number (see `printfmt`)
const PERCENT = '%'
const KEEPPOINT = '#'    # the flag that keeps the point
const INTCONVERSION = 'd'
const FLOATCONVERSION = 'f'
const ECONVERSION = 'E'
const DCONVERSION = 'e'  # which is written as a D
const TAGMARK = '|'
const MINIMAL = "-"
const MINIMALTAG = TAGMARK * MINIMAL
const PARTS = 2          # a format and its tag, or its text

#  The characters of a class: those of a keyword, the printable, and the printable but a space, an equals sign, or both
const KEYSET = "A-Z0-9_-"
const PRINTABLESET = " -~"
const UNSPACEDCHAR = "[!-<>-~]"
const SPACEDCHAR = "[ -<>-~]"
const KEYWD_CHARS = "[" * KEYSET * "]"
const ASCII_CHARS = "[" * PRINTABLESET * "]"
const VALUE_TOKEN = "[ " * KEYSET * "]{" * string(KEYLENGTH) * "}" * EQUAL_TOKEN
const VALUE_KEY = KEYWD_CHARS*"*?"
#  The keywords that have a meaning to a card
const END = "END"
const COMMENT = "COMMENT"
const HISTORY = "HISTORY"
const HIERARCH = "HIERARCH"
const CONTINUE = "CONTINUE"
#  The mandatory keywords of a header (Sect. 4.4.1)
const SIMPLE = "SIMPLE"
const XTENSION = "XTENSION"
const BITPIX = "BITPIX"
const NAXIS = "NAXIS"
const PCOUNT = "PCOUNT"
const GCOUNT = "GCOUNT"
#  The logical values (Sect. 4.2.2), and the words that CFITSIO reads as them
const TRUE = "T"
const FALSE = "F"
const TRUEWORD = "TRUE"
const FALSEWORD = "FALSE"
const TRUTHS = (TRUE, TRUEWORD)

#  The keyword fields of commentary and END, and the beginnings of the records of HIERARCH and CONTINUE
const COMMENTFIELD = rpad(COMMENT, KEYLENGTH)
const HISTORYFIELD = rpad(HISTORY, KEYLENGTH)
const ENDFIELD = rpad(END, KEYLENGTH)
const HIERARCH_START = HIERARCH * SPACE
const CONTINUE_START = CONTINUE * SPACE^(TOKENLEN - KEYLENGTH)
#  The units of a number at the beginning of its comment, and the spaces after them (Sect. 4.3.2)
const UNITCHARS = "[^\\]]*"
const COMMENTUNITS = Regex("^\\[(" * UNITCHARS * ")\\]( *)")

const BLANKFIELD = " {" * string(KEYLENGTH) * "}"
const COMMENTARY_KEY = COMMENTFIELD * "|" * HISTORYFIELD * "|" * BLANKFIELD
const COMMENT_KEY = COMMENTARY_KEY * "|" * HIERARCH

#  A CONTINUE keyword has no value indicator (Sect. 4.2.1.2).
const VALUE_CARD = "(?!"*COMMENTARY_KEY*"|"*CONTINUE*")(?="*VALUE_TOKEN*")(?<key>"*VALUE_KEY*") *= "
#  A CONTINUE keyword has spaces in bytes 9 and 10 (Sect. 4.2.1.2).
const CONTINUE_CARD = "(?<key>"*CONTINUE*")  "
const COMMENT_CARD = "(?<key>"*COMMENT_KEY*")"*ASCII_CHARS*"{2}"

#  regexes for the first 10 bytes of the cards that have a value, commentary, or a CONTINUE keyword.
const VALUE_CARD_RE    = Regex("^" * VALUE_CARD * "\$")
const COMMENT_CARD_RE  = Regex("^" * COMMENT_CARD * "\$")
const CONTINUE_CARD_RE = Regex("^" * CONTINUE_CARD * "\$")
#  The key of a HIERARCH card that is read or made has any printable ASCII character but the equals sign, as it has in other readers (CFITSIO and astropy), and begins and
#  ends with a character that is not a space. Only a key that has the characters of a keyword (`HIERARCH_TOKENS`) is written strictly (see `verifyhierarch`).
const HIERARCH_KEY = UNSPACEDCHAR * "(?:" * SPACEDCHAR * "*?" * UNSPACEDCHAR * ")?"
#  regex for a HIERARCH record with an equals sign after a key.
const HIERARCH_ASSIGN_RE = Regex("^" * HIERARCH_START * SPACEDCHAR * "*?" * UNSPACEDCHAR * " *=")
const HIERARCH_PREFIX_RE = Regex("^" * HIERARCH * " +", "i")
const NAXISN_RE = Regex("^" * NAXIS * "\\d{1,3}\$")

const END_IMAGE = END * SPACE^(CARDLENGTH - ncodeunits(END))

#  The keywords of the records that have no value, and what is repaired of the value field of a card that other readers read (see `valuefield`)
const COMMENTARY = ("", COMMENT, HISTORY, HIERARCH)
const CONTROLSET = "\\x00-\\x1f\\x7f"
const CONTROL_CHARS = Regex("[" * CONTROLSET * "]")
#  The beginning of a value field, and the characters of a string, in which a quote is two
const LEADING = "^ *"
const QUOTEDCHARS = "(?:[^']|'')*"
const OPEN_STRING_RE = Regex(LEADING * QUOTE)
#  (possessive, so that two quotes are not taken as a closing quote)
const CLOSED_STRING_RE = Regex(LEADING * QUOTE * QUOTEDCHARS * "+" * QUOTE)

#  The parts of the patterns of keywords
anycase(pattern) = "(?i:" * pattern * ")"
either(patterns...) = "(?:" * join(patterns, "|") * ")"

const NAMECHAR = "[^ =]"
const KEYGROUP = "(?<key>" * NAMECHAR * "++)"
const TO_EQUALS = "[^=]*"
const ANYFIELD = ".{" * string(KEYLENGTH) * "}"
const SHORTFIELD = ".{0," * string(KEYLENGTH) * "}"
const COMMENTARYWORDS = join((COMMENT, HISTORY, CONTINUE), "|")
const WORDEND = "[ =]"
#  the equals sign and the space of bytes 9 and 10
const INDICATED = ANYFIELD * EQUAL_TOKEN

#  The keyword field, up to the equals sign, in which a tab is read as a space. That of a COMMENT, HISTORY, or blank keyword is bytes 1 to 8.
const KEYWORD_FIELD = Regex("^" * either(COMMENTFIELD, HISTORYFIELD, CONTINUE_START, SPACE^KEYLENGTH,
	TO_EQUALS * "+(?==)", SHORTFIELD), "s")
#  What CFITSIO reads as commentary: these keywords, a record without an equals sign, and one of no more than 8 characters
const CFITSIO_COMMENTARY = Regex("^" * either(COMMENTFIELD, HISTORYFIELD, ENDFIELD, CONTINUE,
	BLANKFIELD, TO_EQUALS * "\$", SHORTFIELD * " *\$"), "s")
#  A record that begins with the name of a commentary keyword in any case is commentary, although CFITSIO reads a value from some
const COMMENTARY_WORD = Regex("^" * anycase(COMMENTARYWORDS) * WORDEND)
#  A keyword of CFITSIO and the equals sign of its value, with only spaces between them: that of bytes 9 and 10, or the first
const INPLACE = "(?=" * INDICATED * ")" * KEYGROUP * " *+(?<=^" * ANYFIELD * ")="
const ELSEWHERE = "(?!" * INDICATED * ")" * KEYGROUP * " *="
const CFITSIO_KEYWORD = Regex("^(?!" * anycase(HIERARCH_START) * ")(?|" * INPLACE * "|" * ELSEWHERE * ")", "s")
#  The equals sign after which CFITSIO reads a value
const CFITSIO_INDICATOR = Regex("^" * either(HIERARCH_START * TO_EQUALS * "=",
	"(?!" * HIERARCH_START * ")" * either(INDICATED, TO_EQUALS * "=")), "s")
#  A keyword of what can be interpreted, and the equals sign of its value
const UNKEYED = "(?!" * anycase(" *" * either(COMMENTARYWORDS) * WORDEND * "|" * HIERARCH_START) * "|" * BLANKFIELD * ")"
const LENIENT_KEYWORD = Regex("^" * UNKEYED * " *" * KEYGROUP * " *=", "s")
const LENIENT_HIERARCH = Regex("^" * anycase(HIERARCH) * " +" * NAMECHAR * TO_EQUALS * "=")
#  The name that CFITSIO reads: what follows HIERARCH to the equals sign, or what precedes a space or an equals sign
const CFITSIO_NAME = Regex("^(?|" * HIERARCH_START * "(" * TO_EQUALS * "+)=|(" * NAMECHAR * "*+))", "s")
#  The name of a commentary record
const COMMENTARY_NAME = Regex("^" * NAMECHAR * "{0," * string(KEYLENGTH) * "}")

#  regex for a FITS standard compliant (FSC) keyword.
const KEY_FSC = Regex("^" * KEYWD_CHARS * "{0," * string(KEYLENGTH) * "}\$")
const NON_KEY_TEXT = Regex("[^" * KEYSET * "]")
#  regex for the tokens of a HIERARCH keyword, which are separated by spaces and
#  contain only characters that are legal in a FITS keyword.
const TOKEN = KEYWD_CHARS * "+"
const HIERARCH_TOKENS = Regex("^" * TOKEN * "(?: +" * TOKEN * ")*\$")
#  regex for the tokens of a HIERARCH keyword that is read or made
const HIERARCH_LENIENT_TOKENS = Regex("^" * HIERARCH_KEY * "\$")

#  regex for FSC real number substring.
#  The sign of a number, the digits of its mantissa, and those of its exponent
const SIGN = "[+-]?"
const MANTISSA = "(?:\\.\\d+|\\d+(?:\\.\\d*)?)"
const EXPONENTDIGITS = SIGN * "\\d+"
const DIGITS_FSC_STR_2 = MANTISSA * "(?:[" * DEXPONENT * EXPONENT * "]" * EXPONENTDIGITS * ")?"
const NUMBER_FSC_STR_2 = SIGN * DIGITS_FSC_STR_2

#  FSC commentary card string which must contain printable ASCII
#  characters.
const ASCII_TEXT = Regex(ASCII_CHARS * "*\\Z")
const NON_ASCII_TEXT = Regex("[^" * PRINTABLESET * "]")

#  check for a valid value & comment string. The value group returns a
#  match for a FITS string, boolean, number, and complex value,
#  otherwise it returns 'missing'. The comment field returns a match
#  when the comment separator is found, though the comment may be an
#  empty string.
#
#  The <strg> regex is not correct for all cases, but it comes pretty
#  darn close.  It appears to find the end of a string rather well,
#  but will accept strings with an odd number of single quotes,
#  instead of issuing an error.  The FITS standard appears vague on
#  this issue and only states that a string should not end with two
#  single quotes, whereas it should not end with an even number of
#  quotes to be precise.
#
#  Note that a non-greedy match is done for a string, since a greedy
#  match will find a single-quote after the comment separator
#  resulting in an incorrect match.
#  The exponent letters of the other standards may be in lower case, which the FITS Standard does not allow
const ANYLETTERS = DEXPONENT * EXPONENT * lowercase(DEXPONENT * EXPONENT)
const NUMBER_ANYCASE = SIGN * MANTISSA * "(?:[" * ANYLETTERS * "]" * EXPONENTDIGITS * ")?"

#  The parts of the patterns of a value field: its string, logical value, numbers, and comment
const STRINGCHARS = "(?:[ -&(-~]|''|)*?"
const FIELDEND = "(?=\$|/| )"
const LOGICALFIELD = "(?<bool>[" * FALSE * TRUE * "])|"
numberfield(number) = "(?<numr>" * number * ")|"
complexgroup(number) = "(?<cplx>\\( *(?<real>" * number * ") *, *(?<imag>" * number * ") *\\))"
complexfield(number) = complexgroup(number) * "|"
const MISSINGFIELD = "(?<miss> *)"
const SLASHFIELD = "(?<slash>/)? *"
const COMMENTTEXT = "(?<comment>[!-~][ -~]*?)?(?= *\$) *\$"

#  regexes for a value field with the real numbers of a number regex.
valuefsc(number) = Regex(
	LEADING * "(?:" *
	"(?<strg>'" * STRINGCHARS * "(?<ampr>&)? *')" * FIELDEND * "|" *
	LOGICALFIELD * numberfield(number) * complexfield(number) * MISSINGFIELD *
	") *" * SLASHFIELD * COMMENTTEXT)

hierarchfsc(number) = Regex(
	LEADING * "(?<key>" * HIERARCH_KEY * ")" * " *(?<equal>=) *" * "(?:" *
	"(?<strg>'" * STRINGCHARS * "')" * FIELDEND * "|" *
	LOGICALFIELD * numberfield(number) * complexfield(number) * MISSINGFIELD *
	") *" * SLASHFIELD * COMMENTTEXT)

const VALUE_FSC_2    = valuefsc(NUMBER_FSC_STR_2)
const HIERARCH_FSC   = hierarchfsc(NUMBER_FSC_STR_2)

#  The value fields of CFITSIO and of what can be interpreted have the groups of those of the FITS Standard, but their comment need not have a slash.
#  (Their tabs are spaces when they are matched, see `blanked`)
const TEXTEND = " *\\z"
const TOKENEND = "(?=\\z|[ /])"
const WORDCHARS = "[A-Za-z0-9]"
const VALUEENDS = "[A-Za-z0-9.)]"      # the last character of a logical, number, or complex value
#  Text without a slash after such a value may not begin like more of a number
const NUMBERLIKE = "(?!" * either("[\\d+.\\-]", "[" * ANYLETTERS * "]" * SIGN * "\\d") * ")"
const SLASHMARK = " *(?<slash>/) *"
const PLAINTEXT = "(?<comment>[^ ].*?)?" * TEXTEND
const LOGICALWORDS = either(TRUEWORD, FALSEWORD, TRUE, FALSE)
#  A string ends at its first quote that is not one of two
const CONTINUEDSTRING = QUOTE * "(?>(?:[^']|'')*?(?<ampr>&)? *'(?!'))"
const PLAINSTRING = QUOTE * "(?>(?:[^']|'')*?'(?!'))"
const HIERARCH_FIELD = " *(?<key>" * HIERARCH_KEY * ") *(?<equal>=)"

#  A value of CFITSIO ends at a space or a slash, and text after a string or after a space is its comment
cfitsiofield(string) = " *" * either(
	"(?<strg>" * string * ")" * TOKENEND,
	either("(?<bool>" * LOGICALWORDS * ")", "(?<numr>" * NUMBER_ANYCASE * ")") * TOKENEND,
	complexgroup(NUMBER_ANYCASE),
	"(?<miss>)(?= *(?:\\z|/))") *
	either(SLASHMARK, "(?<=') +", "(?<=" * VALUEENDS * ") ++" * NUMBERLIKE, " *(?=\\z)") * PLAINTEXT

#  What can be interpreted has text after any value, and logical values in either case
lenientfield(string) = " *" * either(
	"(?<strg>" * string * ")",
	"(?<bool>" * anycase(LOGICALWORDS) * ")(?!" * WORDCHARS * ")",
	"(?<numr>" * NUMBER_ANYCASE * ")",
	complexgroup(NUMBER_ANYCASE),
	"(?<miss>)") *
	either(SLASHMARK, "(?<=') ++", "(?<=" * VALUEENDS * ") ++" * NUMBERLIKE, " *(?=\\z)") * PLAINTEXT

const VALUE_CFITSIO    = Regex("^" * cfitsiofield(CONTINUEDSTRING), "s")
const HIERARCH_CFITSIO = Regex("^" * HIERARCH_FIELD * cfitsiofield(PLAINSTRING), "s")
const VALUE_LENIENT    = Regex("^" * lenientfield(CONTINUEDSTRING), "s")
const HIERARCH_LENIENT = Regex("^" * HIERARCH_FIELD * lenientfield(PLAINSTRING), "s")

#  values must be right padded to 8 characters
const XTENSION_VALUES = ("BINTABLE", "IMAGE", "TABLE")
