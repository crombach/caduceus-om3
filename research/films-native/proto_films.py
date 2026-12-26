"""The films of the #203 prototype: the released ones, with the settings a COLOR profile has."""
import pathlib, struct, sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'card'))
import mkfilms

LOOKS = mkfilms.parts_of((ROOT / 'releases/v0.42.1/FILMS.BIN').read_bytes())['LOOKS.BIN']
# LOOKS.BIN's records (card/mkprofiles.py): 12 saturations, shading, highlights, midtones, shadows, sharpness, contrast,
# in the order of the stock '*' table
ORDER = [*range(24, 36), 43, 46, 45, 44, 42, 41]
RECORDS, RECORD, NAMES, NAME, N_FILMS = 32, 64, 1312, 16, 20
FILMS = [[struct.unpack_from('b', LOOKS, RECORDS + RECORD * n + i)[0] for i in ORDER] for n in range(N_FILMS)]
FILM_NAMES = [LOOKS[NAMES + NAME * n:][:NAME].rstrip(b'\0').decode('ascii') for n in range(N_FILMS)]
