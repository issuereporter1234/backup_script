#!/usr/bin/env bash

throw_error(){
	echo "Usage: $0 <source> <destination> <number of last files to save> " >&2
	exit 1
}

if [ "$#" -ne 3 ]; then	
	throw_error
fi
re='^[1-9][0-9]*$'
if ! [[ $3 =~ $re ]] ; then
	throw_error
fi

	
source_folder="$1"
destination_folder="$2"
today=$(date +"%Y-%m-%d_%H-%M-%S")
new_file="backup_$today"
clean_up(){
	rm  "$destination_folder"/"$new_file".tar.gz
	printf "%s: Backup interrupted. File deleted.\n" "$today" >> "$destination_folder"/backup.log
       exit	130	
}


is_inside(){
	local child parent
	child=$(realpath -m "$1")
	parent=$(realpath -m "$2")

	[[ "$child" == "$parent" || "$child" == "$parent"/* ]]

}

if is_inside "$destination_folder" "$source_folder"; then
	echo "The destination can't be inside a source"
	exit 1
fi


trap clean_up SIGINT
if ! [[ -d "$source_folder" ]]; then	
	echo "The source does not exist" >&2
	exit 1
fi
if ! [[ -d "$destination_folder" ]]; then
	echo "The destination does not exist" >&2
	exit 1
fi
if ! [[ -w "$destination_folder" ]]; then	
	echo "The directory is not writable" >&2
	exit 1
fi
if tar -czf "$destination_folder"/"Unfinished_file_$today.tar.gz" "$source_folder"; then
	mv "$destination_folder"/"Unfinished_file_$today.tar.gz" "$destination_folder"/"$new_file".tar.gz
	echo "Backup made."
else
	rm "$destination_folder"/"$new_file".tar.gz
	echo "Error in tar" >&2
	exit 1
fi

keep=$3
files=( "$destination_folder"/backup_*.tar.gz )
total=${#files[@]}

if (( total > keep )); then
	for file in "${files[@]:0:total-keep}"; do
		rm -- "$file"
		printf "Deleted: %s\n" "$file" >> "$destination_folder"/backup.log
	done
fi


file_size=$(du -h "$destination_folder"/"$new_file".tar.gz | awk '{ print $1 }')
printf "New backup file: %s\n" "$new_file" >> "$destination_folder"/backup.log
printf "Size: %s\n" "$file_size" >> "$destination_folder"/backup.log
