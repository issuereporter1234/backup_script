# backup.sh

A small Bash script that creates a timestamped `.tar.gz` backup of a folder and keeps only the newest N backups in the destination.

## Features

- Compressed backup with the date and time in the file name
- Automatic rotation: only the newest N backups are kept, older ones are deleted
- Logging to `backup.log` (new file, size, deleted files)
- Argument and folder validation with separate error messages
- Cleanup of an unfinished archive on Ctrl+C or when `tar` fails

## Requirements

- Bash
- `tar`, `du`, `awk`, `date`, `rm` (standard on Linux)

## Usage

```bash
./backup.sh <source> <destination> <number of backups to keep>
```

| Argument | Description |
|---|---|
| `source` | Folder to back up |
| `destination` | Existing, writable folder where archives and `backup.log` are stored |
| `number` | Positive integer (1 or more): how many newest backups to keep |

### Example

```bash
./backup.sh ~/projects /mnt/backup 5
```

Creates `/mnt/backup/backup_2026-12-12_22-30-15.tar.gz`. If there are more than 5 backups in `/mnt/backup`, the oldest ones are deleted.

`backup.log` is written to the destination folder:

```
Deleted: /mnt/backup/backup_2026-12-10_08-00-00.tar.gz
New backup file: backup_2026-12-12_22-30-15
Size: 4.2M
```

## How it works

1. Validates the arguments: exactly 3, and the third must be a positive integer (`0`, letters and negative numbers are rejected).
2. Checks that the source exists, that the destination exists and that it is writable.
3. Creates the archive with `tar -czf`. If `tar` fails, the incomplete archive is removed.
4. Rotation: the file names start with the date, so alphabetical order equals chronological order. The script puts all `backup_*.tar.gz` files into an array and deletes everything except the last N.
5. Writes the result to `backup.log`.

## Exit codes

| Code | Meaning |
|---|---|
| 0 | Success |
| 1 | Wrong arguments, source or destination problem, or `tar` failed |
| 130 | Interrupted with Ctrl+C |

## Known limitations

- Two runs within the same second produce the same file name, so the second overwrites the first.
- Rotation deletes **every** `backup_*.tar.gz` file in the destination beyond the newest N, including ones not created by this script.
- If the destination is inside the source folder, the archive will include earlier backups.
- Errors are printed to stderr but are not written to `backup.log`.
