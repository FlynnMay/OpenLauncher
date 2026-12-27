import 'dart:io';

void standInRepo() {
  var folder = Directory.current;
  while (!Directory('${folder.path}/packs/system').existsSync()) {
    folder = folder.parent;
  }
  Directory.current = folder;
}
