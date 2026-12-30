# Troubleshooting

| Symptom | What to check |
| --- | --- |
| Move the meter outside the selected log | Even a corner of the dashboard can obstruct OCR. Pause, use **Select log** on the text alone, then click **Overlay** directly or move the dashboard to another screen. |
| Overlay disappears | Ctrl+Alt+H toggles the overlay. Click the minimised dashboard on the taskbar or use Ctrl+Alt+D. If placement fails, select fewer overlay statistics. |
| No hits | Scroll Combat to the bottom and confirm English OCR can read the text in **Check log**. Start capture before a new attack. Existing lines form the baseline. |
| Clipping warning | Include the ends of wrapped lines. Reselect after resizing the game or moving chat. |
| Red status or rising queue | Check **OCR settings and results**. Try a lower target FPS if processing falls behind. Try Raid mode in busy groups. A larger cache cannot restore lines that were never captured. |
| Gaps despite zero dropped frames | Rapid scrolling can replace the entire visible log between reads. Maximise visible lines and remove unrelated channels. A gap is a warning, not a count of lost hits. |
| Top crit is blank | Check whether the log includes confirmation rolls or Spell Crit notices. A large hit alone cannot establish a critical. Other effects can separate the notice from its damage. |
| Wrong quest title | Pause and select just the objectives heading with **Select title**. Correct and remember the title. The map may show a different location. Use manual tracking if needed. |
| Missing party damage | Only visible log events can be counted. Enter companion names exactly as displayed. Shared Mantle attribution is approximate. |
| Video replay asks for FFmpeg | Choose a trusted local ffmpeg.exe again if its folder moved. Live capture does not need it. |

Still seeing a problem? [Collect a test run](Testing-Guide.md) or [open an issue](https://github.com/Nightsun33/DDO-Combat-Meter/issues).



## Cannot save character.txt

Use **Save folder** to choose a writable location, then restart. If a drive is disconnected, reconnect it before launching. [Storage guide](Quick-Start.md#choose-where-to-save)
