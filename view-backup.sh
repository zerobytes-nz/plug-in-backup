#!/usr/bin/env bash
# Look inside a backup: unpacks a temporary copy, opens it in your file
# manager, and deletes the copy when you are done.
# Needs restore.sh in the same folder.
exec bash "$(dirname "$(realpath "$0")")/restore.sh" view
