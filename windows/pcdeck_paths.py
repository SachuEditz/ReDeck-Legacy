"""Machine-local data, never part of the executable bundle."""
import os
from pathlib import Path
HOME=Path(os.environ.get("LOCALAPPDATA",str(Path.home())))/"PCDeck"
DATA=HOME/"data"
