#  The times of astropy.io.fits for the operations of benchmarks.jl, which writes the files that are read here, and runs this script:
#
#      python astropyfits.py directory
#
#  A line of the output is the key of an operation and its time in seconds, separated by a tab.

import os
import platform
import sys
import time

import astropy
import numpy as np
from astropy.io import fits

DIR = sys.argv[1]
N = 2048


def path(name):
    return os.path.join(DIR, name)


def native(array):
    """A contiguous array in the byte order of the machine, which is what FITSFiles and cfitsio give."""
    array = np.asarray(array)
    if array.dtype.isnative:
        return array
    if array.flags.c_contiguous and array.flags.writeable:
        array.byteswap(inplace=True)
        return array.view(array.dtype.newbyteorder("="))
    return array.astype(array.dtype.newbyteorder("="))


def best(key, function, file=None):
    """The shortest of up to 20 runs in 10 seconds, as benchmarks.jl has it. A `file` is removed before each run."""

    def once():
        if file is not None and os.path.exists(file):
            os.remove(file)
        start = time.perf_counter()
        result = function()
        elapsed = time.perf_counter() - start
        del result
        return elapsed

    once()  # not timed
    times = []
    begun = time.perf_counter()
    while len(times) < 20 and (not times or time.perf_counter() - begun < 10):
        times.append(once())
    print(f"{key}\t{min(times)}", flush=True)


def readimage(file, hdu=0):
    #  Without `memmap = False` the data are mapped, and are not read
    with fits.open(file, memmap=False) as hdus:
        return native(hdus[hdu].data)


def readtable(file):
    with fits.open(file, memmap=False) as hdus:
        data = hdus[1].data
        return [native(data[name]) for name in data.names]


def writetable(file, names, forms, columns):
    columns = [fits.Column(name=n, format=f, array=a) for n, f, a in zip(names, forms, columns)]
    fits.BinTableHDU.from_columns(columns).writeto(file)


def readfirst(file, column, rows):
    with fits.open(file) as hdus:
        return native(hdus[1].data[column][:rows])


def readheader(file):
    return [(card.keyword, card.value, card.comment) for card in fits.getheader(file).cards]


print(f"version\tastropy {astropy.__version__}, NumPy {np.__version__}, Python {platform.python_version()}")

for name in ("Int16", "Int32", "Float32"):
    image = readimage(path(f"image_{name}.fits"))
    written = path(f"astropy_image_{name}.fits")
    best(f"read {name}", lambda: readimage(path(f"image_{name}.fits")))
    best(f"write {name}", lambda: fits.PrimaryHDU(image).writeto(written), written)

for table, forms in (("table", ("J", "E", "D", "I")), ("strings", ("8A", "J"))):
    file, written = path(f"{table}.fits"), path(f"astropy_{table}.fits")
    with fits.open(file) as hdus:
        names = hdus[1].data.names
    columns = readtable(file)
    best(f"read {table}", lambda: readtable(file))
    best(f"write {table}", lambda: writetable(written, names, forms, columns), written)

def readgroups(file):
    with fits.open(file, memmap=False) as hdus:
        data = hdus[0].data
        return [native(data.par(name)) for name in data.parnames] + [native(data.data)]


def writegroups(file, names, parameters, array):
    data = fits.GroupData(array, bitpix=-32, parnames=names, pardata=parameters)
    fits.GroupsHDU(data).writeto(file)


file, written = path("groups.fits"), path("astropy_groups.fits")
with fits.open(file) as hdus:
    names = list(hdus[0].data.parnames)
*parameters, array = readgroups(file)
best("read groups", lambda: readgroups(file))
best("write groups", lambda: writegroups(written, names, parameters, array), written)

best("first", lambda: readfirst(path("table.fits"), "d", 1000))
best("header", lambda: readheader(path("header.fits")))
best("keyword", lambda: fits.getheader(path("header.fits"))["KEY0500"])

for key, algorithm in (("rice_Int16", "RICE_1"), ("rice_Float32", "RICE_1"), ("gzip_Int16", "GZIP_1")):
    file, written = path(f"{key}.fits"), path(f"astropy_{key}.fits")
    image = readimage(file, 1)
    #  The defaults of cfitsio, which are not those of astropy: a level of 4 and the first subtractive dither
    hdu = lambda: fits.CompImageHDU(
        image, compression_type=algorithm, tile_shape=(1, N), quantize_level=4, quantize_method=1, dither_seed=1
    )
    best(f"read {key}", lambda: readimage(file, 1))
    best(f"write {key}", lambda: hdu().writeto(written), written)
