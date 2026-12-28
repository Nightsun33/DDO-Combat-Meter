# Sending a test run

For a useful report, describe what you expected, what happened and the approximate time in the run. Include the version, build, quest, difficulty, display resolution, monitor setup, capture FPS, cache length and gap count.

## Save both files from one live run

1. Before leaving, resetting or switching areas, click **CSV**. This pauses capture. Save the suggested DDO-Combat file in Documents/DDO Combat Meter.
2. Click **End run**. In the same folder find the run-Character - Quest - timestamp.json summary. Match character, quest and time. The two timestamps can differ slightly.
3. Keep the original files. The summary alone cannot recreate individual hits.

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
