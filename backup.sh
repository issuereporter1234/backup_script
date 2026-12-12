#!/usr/bin/env bash

if [ "$#" -gt 3 ]; then	
	echo "Usage: $0 <source> <destination> [--keep N] " >&2
	exit 1
fi
if [ "$#" -lt 2 ]; then
	echo "Usage: $0 <source> <destination> [--keep N] " >&2
	exit 1
fi
	
source_folder=$1
destination_folder=$2
number=$3

if ls "$source_folder" > /dev/null; then
	today=$(date +"%Y-%m-%d_%H-%M")
	if tar -czf "$destination_folder"/backup_"$today".tar.gz "$source_folder"; then
		:
	else
		echo "The destination is not writabe"
		exit 1
	fi
else
	echo "The source does not exist"
	exit 1
fi

ls -1 backup_*.tar.gz | sort -r | tail -n +4 | while IFS= read -r file; do
    rm -- "$file"
done
