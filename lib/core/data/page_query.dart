/// Shared pagination contract for Supabase-backed feature repositories.
///
/// Page numbers are zero-based. Repositories should request a stable sort order
/// (including a unique tie-breaker such as `id`) when paging mutable datasets.
enum SortDirection { ascending, descending }

class PageQuery {
  factory PageQuery({
    int page = 0,
    int pageSize = 25,
    String? sortBy,
    SortDirection sortDirection = SortDirection.descending,
  }) {
    if (page < 0) {
      throw ArgumentError.value(page, 'page', 'Page index must be zero or greater.');
    }
    if (pageSize < 1 || pageSize > 100) {
      throw ArgumentError.value(pageSize, 'pageSize', 'Page size must be between 1 and 100.');
    }
    final normalizedSort = sortBy?.trim();
    if (normalizedSort != null &&
        normalizedSort.isNotEmpty &&
        !RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(normalizedSort)) {
      throw ArgumentError.value(sortBy, 'sortBy', 'Sort field must be a simple database column name.');
    }
    return PageQuery._(
      page: page,
      pageSize: pageSize,
      sortBy: normalizedSort?.isEmpty == true ? null : normalizedSort,
      sortDirection: sortDirection,
    );
  }

  const PageQuery._({
    required this.page,
    required this.pageSize,
    required this.sortBy,
    required this.sortDirection,
  });

  final int page;
  final int pageSize;
  final String? sortBy;
  final SortDirection sortDirection;

  int get offset => page * pageSize;
  int get endExclusive => offset + pageSize;
}

/// A consistent page response with a total count supplied by the data source.
class PageResult<T> {
  factory PageResult({
    required PageQuery query,
    required List<T> items,
    required int totalCount,
  }) {
    if (totalCount < 0) {
      throw ArgumentError.value(totalCount, 'totalCount', 'Total count cannot be negative.');
    }
    if (items.length > query.pageSize) {
      throw ArgumentError.value(items.length, 'items', 'A page cannot exceed its requested page size.');
    }
    return PageResult._(
      query: query,
      items: List<T>.unmodifiable(items),
      totalCount: totalCount,
    );
  }

  const PageResult._({
    required this.query,
    required this.items,
    required this.totalCount,
  });

  final PageQuery query;
  final List<T> items;
  final int totalCount;

  int get pageCount => totalCount == 0 ? 0 : (totalCount + query.pageSize - 1) ~/ query.pageSize;
  bool get hasPreviousPage => query.page > 0 && totalCount > 0;
  bool get hasNextPage => query.endExclusive < totalCount;
}
