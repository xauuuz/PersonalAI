/// A file being generated live in Build's Creator Mode. Content is kept as
/// lines (not a single string) so the UI can highlight newly-added lines
/// individually as they appear.
class BuildFile {
  String name;
  List<String> lines;

  BuildFile({required this.name, required String content}) : lines = content.split('\n');

  String get content => lines.join('\n');

  factory BuildFile.fromJson(Map<String, dynamic> json) => BuildFile(
        name: (json['name'] ?? 'untitled.dart').toString(),
        content: (json['content'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {'name': name, 'content': content};
}
