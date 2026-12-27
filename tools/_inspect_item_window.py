import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import NecroDancerModifier as module


app = module.Trainer()
app.after(1200, app.open_item_window)
app.mainloop()
