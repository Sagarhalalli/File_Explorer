/// Sorting criteria supported by the File Explorer.
enum SortField {
  name('name', 'Name'),
  modified('modified', 'Date Modified'),
  size('size', 'Size'),
  type('type', 'Type');

  const SortField(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

/// Sort direction.
enum SortDirection {
  asc('asc', 'Ascending'),
  desc('desc', 'Descending');

  const SortDirection(this.apiValue, this.label);
  final String apiValue;
  final String label;

  SortDirection get toggled =>
      this == SortDirection.asc ? SortDirection.desc : SortDirection.asc;
}

/// High-level entry type filters matching the backend categories.
enum EntryFilterType {
  all('all', 'All'),
  folders('folders', 'Folders'),
  files('files', 'Files'),
  images('images', 'Images'),
  documents('documents', 'Documents'),
  code('code', 'Code'),
  media('media', 'Media'),
  archives('archives', 'Archives'),
  other('other', 'Other');

  const EntryFilterType(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

/// Display layout mode for the directory contents pane.
enum ExplorerViewMode { list, grid }
