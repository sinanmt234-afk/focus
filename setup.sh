#!/usr/bin/env bash
# Generates the Flutter platform folders and applies our sources on top.
set -e
rm -rf app
flutter create --org com.example --project-name focuslock --platforms=android,windows app
cp -r src/lib/. app/lib/
cp src/pubspec.yaml app/pubspec.yaml
cp -r src/android/. app/android/
cd app && flutter pub get
