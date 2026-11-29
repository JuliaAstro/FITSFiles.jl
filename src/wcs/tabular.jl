#  The -TAB algorithm of the coordinates by table lookup (Greisen et al. 2006, Sect. 6): the coordinate of an axis is looked up in a coordinate array of a binary table of
#  another HDU of the file, with the indexing vector of the axis, if it has one. The lookup is that of WorldCoordinates (`WC.TableLookup`).

#  The key of the task-local storage that is true while the HDUs of a file are read: a WCS that has a -TAB axis cannot be made until all of the HDUs are read, since the table
#  that it needs may follow it, so it is made afterwards (see `maketables!`)
const TABLATER = :fitsfiles_tablater

#  The transformation of the indexing values ψ_m of the M axes of a coordinate array (Eq. 87), which are the inputs `ψ1`, ..., `ψM`, to the coordinates C_m (Eqs. 88 and 89),
#  which are the outputs `C1`, ..., `CM`
struct TableAlgorithm{M, L, B}
    forward::L
    backward::B
end
TableAlgorithm(table::WC.TableLookup{M}) where M = TableAlgorithm{M, typeof(WC.lookup(table)), typeof(WC.lookup_inv(table))}(WC.lookup(table), WC.lookup_inv(table))

tabkeys(prefix, M) = ntuple(m -> Symbol(prefix, m), M)

function (algorithm::TableAlgorithm{M})(coordinate::NamedTuple) where M
    C = algorithm.forward((ψ = M == 1 ? coordinate.ψ1 : values(coordinate),)).C
    NamedTuple{tabkeys(:C, M)}(M == 1 ? (C,) : C)
end

#  The inverse is the transformation of the coordinates to the indexing values
struct InverseTableAlgorithm{M, A}
    algorithm::A
end
InverseTableAlgorithm(algorithm::TableAlgorithm{M}) where M = InverseTableAlgorithm{M, typeof(algorithm)}(algorithm)

function (inverse::InverseTableAlgorithm{M})(coordinate::NamedTuple) where M
    ψ = inverse.algorithm.backward((C = M == 1 ? coordinate.C1 : values(coordinate),)).ψ
    NamedTuple{tabkeys(:ψ, M)}(M == 1 ? (ψ,) : ψ)
end

WC.inverse(algorithm::TableAlgorithm) = InverseTableAlgorithm(algorithm)
WC.inverse(inverse::InverseTableAlgorithm) = inverse.algorithm
WC.outputkeys(::TableAlgorithm{M}) where M = tabkeys(:C, M)
WC.outputkeys(::InverseTableAlgorithm{M}) where M = tabkeys(:ψ, M)

#  The axes that have the algorithm code TAB
tabaxes(keywords) = [i for (i, ctype) in enumerate(keywords.ctype) if splitctype(ctype)[2] == "TAB"]

#  Whether the keywords need other HDUs of the file: a -TAB axis needs its table, and a distortion of Paper IV that is a lookup needs its distortion array
needstables(keywords) = !isempty(tabaxes(keywords)) || any(d -> d.code == "Lookup", values(keywords.distortions))

#  The HDUs that have the tables, which are given as an HDU, or a collection of HDUs
tablehdus(tables::HDU) = (tables,)
tablehdus(tables) = tables

#  The binary table with the EXTNAME, EXTVER, and EXTLEVEL (Sect. 6.1.3): the result is undefined if the file has none of them, or more than one, and the version and the level
#  of a table are 1 if the table does not have them
function tabletable(tables, extname::AbstractString, extver::Integer, extlevel::Integer)
    found = [hdu for hdu in tablehdus(tables) if hdu isa HDU{Bintable} &&
        strip(string(get(getfield(hdu, :cards), "EXTNAME", ""))) == extname &&
        get(getfield(hdu, :cards), "EXTVER", 1) == extver && get(getfield(hdu, :cards), "EXTLEVEL", 1) == extlevel]
    length(found) == 1 || throw(ArgumentError("The file has $(isempty(found) ? "no" : "more than one") binary table with the EXTNAME $(repr(extname)), the EXTVER $extver, and the " *
        "EXTLEVEL $extlevel (Sect. 6.1.3), which the -TAB axes need."))
    first(found)
end

#  The array of the only cell of the column, whose name is not case sensitive (Sect. 6.1.3): the column must be one, and the table must have only one row
function tabcolumn(hdu, name::AbstractString)
    data = hdu.data
    data isa NamedTuple || throw(ArgumentError("The binary table of the -TAB axes does not have its columns as a NamedTuple, which is the data of a table that is not structured as records."))
    found = [key for key in keys(data) if uppercase(String(key)) == uppercase(name)]
    length(found) == 1 || throw(ArgumentError("The binary table has $(isempty(found) ? "no" : "more than one") column with the TTYPE $(repr(name)) (Sect. 6.1.3)."))
    column = data[only(found)]
    cell = if eltype(column) <: AbstractArray
        length(column) == 1 || throw(ArgumentError("The binary table must have only one row (Sect. 6.1.3), but it has $(length(column))."))
        column[1]
    else
        size(column, 1) == 1 || throw(ArgumentError("The binary table must have only one row (Sect. 6.1.3), but it has $(size(column, 1))."))
        selectdim(column, 1, 1)
    end
    eltype(cell) <: Real || throw(ArgumentError("The column $(repr(name)) of the binary table is not an array of real numbers."))
    Float64.(collect(cell))
end

#  The algorithms of the -TAB axes of the keywords, one for each coordinate array, which the axes with the same table and column share (Sect. 6.1.3): the axes of a coordinate
#  array are the axes that have PVi_3 of its axis m, which must be all of the M axes of the array, and the coordinate array has the dimensions (M, K1, ..., KM). The
#  axes of an array are in the order of m. Each is a pair of the axes, and the algorithm.
function tabalgorithms(keywords, tables)
    axes = tabaxes(keywords)
    algorithms = Pair{Tuple, TableAlgorithm}[]
    isempty(axes) && return algorithms
    isnothing(tables) && throw(ArgumentError("CTYPE$(first(axes)) is $(repr(rstrip(keywords.ctype[first(axes)]))), whose coordinates are in a binary table of another HDU of the file, " *
        "which is not given."))
    text(i, m) = strip(get(keywords.ps, (i, m), ""))
    number(i, m, default) = begin
        value = get(keywords.pv, (i, m), Float64(default))
        isinteger(value) || throw(ArgumentError("PV$(i)_$m is $value, which must be an integer."))
        Int(value)
    end
    groups = Dict{Tuple{String, Int, Int, String}, Vector{Int}}()
    for i in axes
        isempty(text(i, 0)) && throw(ArgumentError("PS$(i)_0, the EXTNAME of the table of the -TAB axis $i, is required (Sect. 6.1.3), but the header does not have it."))
        isempty(text(i, 1)) && throw(ArgumentError("PS$(i)_1, the column of the coordinate array of the -TAB axis $i, is required (Sect. 6.1.3), but the header does not have it."))
        key = (text(i, 0), number(i, 1, 1), number(i, 2, 1), uppercase(text(i, 1)))
        push!(get!(groups, key, Int[]), i)
    end
    for ((extname, extver, extlevel, column), group) in sort!(collect(groups); by = last)
        M = length(group)
        m = [number(i, 3, 1) for i in group]
        sort(m) == 1:M || throw(ArgumentError("The -TAB axes $(join(group, ", ")) of the coordinate array $(repr(column)) have PVi_3 of $(join(m, ", ")), which must be the axes 1 to $M of " *
            "the array (Sect. 6.1.3)."))
        group = group[sortperm(m)]
        hdu = tabletable(tables, extname, extver, extlevel)
        C = tabcolumn(hdu, column)
        ndims(C) == 1 && M == 1 && (C = reshape(C, 1, :))
        (ndims(C) == M + 1 && size(C, 1) == M) || throw(ArgumentError("The coordinate array $(repr(column)) of the -TAB axes $(join(group, ", ")) has the size $(size(C)), but it must " *
            "have the dimensions (M, K1, ..., KM) of M = $M (Sect. 6.1.3)."))
        Ψ = ntuple(M) do k
            index = text(group[k], 2)
            isempty(index) ? Float64[] : vec(tabcolumn(hdu, index))
        end
        table = try
            WC.TableLookup(Ψ, C)
        catch e
            e isa ErrorException ? throw(ArgumentError("The coordinate array $(repr(column)) of the -TAB axes $(join(group, ", ")): $(e.msg)")) : rethrow()
        end
        push!(algorithms, Tuple(group) => TableAlgorithm(table))
    end
    algorithms
end

#  The HDU with the WCSs
withwcs(hdu::HDU{S}, wcs) where S = HDU{S}(getfield(hdu, :cards), getfield(hdu, :data), wcs)

#  The WCSs of the HDUs of a file that have a -TAB axis, which are made after all of the HDUs are read, since their tables may follow them. A WCS that cannot be made is a
#  warning, and is not used, which is what the HDU does for any WCS.
function maketables!(hdus::AbstractVector)
    for (j, hdu) in enumerate(hdus)
        cards = getfield(hdu, :cards)
        made = WCS[]
        for version in wcsversions(cards)
            haskey(hdu.wcs, wcskey(version)) && continue
            try
                keywords = Logging.with_logger(Logging.NullLogger()) do
                    wcskeywords(cards, version)
                end
                needstables(keywords) || continue
                forward, backward = transforms(keywords, hdus)
                push!(made, WCS(values(keywords)..., forward, backward))
            catch e
                e isa InterruptException && rethrow()
                message = e isa ArgumentError ? e.msg : sprint(showerror, e)
                @warn "The WCS of version $(repr(version)) cannot be made: $message$(endswith(message, '.') ? "" : ".") It is not used."
            end
        end
        isempty(made) || (hdus[j] = withwcs(hdu, (values(hdu.wcs)..., made...)))
    end
    #  (the tables, whose WCSs of the image of a column and of the pixel list have the -TAB axes of the keywords of a table, have them made too, with the WCSs that are made as they are)
    for (j, hdu) in enumerate(hdus)
        S = typeofhdu(hdu)
        (S === Table || S === Bintable) || continue
        made = makecolumnwcs(getfield(hdu, :cards), hdu.wcs, S, hdus)
        count(w -> w isa WCS, wcsleaves(made)) > count(w -> w isa WCS, wcsleaves(hdu.wcs)) && (hdus[j] = withwcs(hdu, made))
    end
    hdus
end

#  The WCSs of the pixel list of a table, and of the images of its columns
wcsleaves(wcs::NamedTuple) = reduce(vcat, (value isa WCS ? [value] : collect(values(value)) for value in values(wcs)); init = WCS[])
