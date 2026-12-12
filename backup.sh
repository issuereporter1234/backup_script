#!/usr/bin/env bash
 trap clean_up SIGINT

throw_error(){
	echo "dUsage: $0 <source> <destination> [--keep N] " >&2
	exit 1
}

if [ "$#" -gt 3 ]; then	
	throw_error
fi
if [ "$#" -lt 2 ]; then
	throw_error
fi
re='^[0-9]+$'
if ! [[ $3 =~ $re ]] ; then
	throw_error
fi
	
source_folder=$1
destination_folder=$2
number=$(( $3 + 1 ))
today=$(date +"%Y-%m-%d_%H-%M")
new_file="backup_"$today""
clean_up(){
	rm -r "$new_file.tar.gz"
	printf "%s: Backup interrupted. File deleted.\n" "$today" >> backup.log 
}
if ls "$source_folder" > /dev/null; then
	if tar -czf "$destination_folder"/"$new_file".tar.gz "$source_folder"; then
		:
	else
		echo "The destination is not writabe"
		exit 1
	fi
else
	echo "The source does not exist"
	exit 1
fi

ls -1 backup_*.tar.gz | sort -r | tail -n +"$number" | while IFS= read -r file; do
    rm -- "$file"
    printf "Deleted: %s\n" "$file" >> backup.log
done


file_size=$(du -h "$new_file".tar.gz | awk '{ print $1 }')
printf "New backup file: %s\n" "$new_file" >> backup.log
printf "Size: %s\n" "$file_size" >> backup.log
