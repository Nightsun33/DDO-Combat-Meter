# Sending a test run

For a useful report, describe what you expected, what happened and the approximate time in the run. Include the version, build, quest, difficulty, display resolution, monitor setup, capture FPS, cache length and gap count.

## Save both files from one live run

1. Before leaving, resetting or switching areas, click **CSV**. This pauses capture. Save the suggested DDO-Combat file in the suggested folder (Data/Exports in portable mode).
2. Click **End run**. In the history folder shown in the title bar (Data/History in portable mode), find the run-Character - Quest - timestamp.json summary. Match character, quest and time. The two timestamps can differ slightly.
3. Keep the original files. The summary alone cannot recreate individual hits.

## Optional diagnostic recording

Recording is off by default. Pause, open **OCR settings and results**, tick **Save diagnostic recording** and apply. Start capture and look for **REC**. Record 30–60 seconds around the issue. Pause or export CSV to finish the file. Resuming starts another segment. Turn the option off after testing.

Find the .dcm files in the Diagnostics subfolder of your save location (Data/Diagnostics in portable mode). The run JSON lists matching filenames under DiagnosticFiles. Each file stops at 256 MiB. Saved masks contain readable text from the selected region. Keep unrelated chat out of view. Check file size before sharing privately and delete recordings when no longer needed.

End the live run and choose **Replay** to open a .dcm without FFmpeg. Offline processing may identify different hits. Skipped diagnostic frames and gaps in the combat log are separate counts.

## Optional video

Record only the Combat text. Begin with a quiet moment, then capture an attack or cast and let the result appear before stopping. Include the timestamps of suspected misses. Replays export CSV separately and do not enter live history.

## Share privately

Review files for character names and OCR text. Crop out personal details or unrelated chat. Send only the relevant files to **ddocombatmeter@gmail.com**. Nothing is emailed automatically.

Use [GitHub Issues](https://github.com/Nightsun33/DDO-Combat-Meter/issues) for public reproduction steps. Keep private logs, account information and settings out of public posts.

## Run the built-in checks

On Windows, open Command Prompt in the src folder and run:

~~~bat
"DDO Combat Meter.cmd" test
~~~

The checks are embedded in the application. They cover recognition, repeated events, critical matching, turn outcomes, exports and settings. They do not measure the accuracy of your live screen capture.

