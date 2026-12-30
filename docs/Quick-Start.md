# Getting started with DDO Combat Meter

[Download the community beta](https://github.com/Nightsun33/DDO-Combat-Meter/releases) and choose **DDO-Combat-Meter-4.30.4.zip** under Assets. Extract the ZIP first. Run the unsigned Windows script **DDO Combat Meter.cmd** after reviewing it. It uses Windows PowerShell, Windows Forms and English OCR.

## Choose where to save

On first launch, choose **Documents** (default), **Application folder** (portable) or **Custom folder**. Existing installations reuse recognised data. To change the location, open **Show runs** if necessary, select **Save folder**, finish the run and restart. The title bar shows the history location. Old files stay in place. Use **Import history** to copy past runs.

For portable use, extract the ZIP to a writable folder on a drive you intend to keep. Keep the entire `Data` folder beside the script, including `ddocm-portable.txt`. Close the app before extracting an upgrade into the same folder. Back up your data before reinstalling Windows. For custom storage, select the same folder again after reinstalling.

## Set up the log

1. Open DDO in windowed or borderless mode. Select **Combat** and scroll to the newest line. Make the panel as tall as practical.
2. Enter the character name. If you use **Use DDO layout**, select the entire game image first. This estimates the log and title positions.
3. For a custom layout, pause and use **Select log**. Drag around just the combat text, including the last letter on each line. Exclude tabs, the scroll bar and the typing area.
4. With two screens, move the dashboard to the second screen, click **Check log** and compare the preview with DDO. Click **Start** before attacking. With one screen, click **Overlay** straight after selection. Look for **LIVE**.

![First launch](../images/setup.png)

## Move the overlay

The dashboard stays minimised on the Windows taskbar. Click it or press **Ctrl+Alt+D** to restore it. If there is no room clear of Combat, the meter may pause.

Press **Ctrl+Alt+L** to unlock, drag clear of Combat, then lock again. Right-click the unlocked overlay to choose statistics. The tray menu is available when locked.

| Shortcut | Action |
| --- | --- |
| Ctrl+Alt+D | Restore the dashboard |
| Ctrl+Alt+H | Show or hide the overlay |
| Ctrl+Alt+P | Pause or resume |
| Ctrl+Alt+R | Confirm saving the summary and resetting |

## Compare runs

Keep the objectives heading visible. Check the detected quest or wilderness name, correct it if necessary, then use **Remember title** and **Auto switch**. With **Known titles only** enabled, register each new area first. For repeated runs in the same area, use **End run** between attempts.

Quest DPS includes downtime. Active DPS estimates time spent fighting. Compare runs with similar difficulty, party size and routes.

**Export CSV before leaving the quest**, resetting or ending the run. Then choose **End run** for the JSON summary. [Testing guide](Testing-Guide.md)

## Optional diagnostic replay

Open **OCR settings and results** while paused. Enable **Save diagnostic recording**, apply, then start. Pause to finish the file. Choose **Replay** and open the .dcm file in the Diagnostics subfolder of your save location (Data/Diagnostics in portable mode). [Recording and privacy instructions](Testing-Guide.md). No FFmpeg is needed for .dcm files.

## Optional video replay

Live capture works without FFmpeg. For video replay, open **OCR settings and results**. **Download FFmpeg** opens the [official download page](https://ffmpeg.org/download.html). For 64-bit Windows 10 or 11, follow the gyan.dev Windows builds link and extract the release essentials ZIP. Use **Choose FFmpeg** to select the local bin/ffmpeg.exe. The meter remembers the location.

End the live run, set character and companion names, then select **Replay**. Choose a video cropped to Combat, up to 1.6 million pixels per frame. Export replay results to CSV and reset before going live again.

