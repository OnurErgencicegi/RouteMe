# Pagination Guide for Profile Data

## Current Status
The profile screen currently loads ALL activities at once, which can cause ANR with large datasets.

## Recommended Implementation

### Backend Changes (get_user_profile.py)
Add limit/offset parameters to `fetch_user_details()`:

```python
def fetch_user_details(target_user_id, target_user_nickname="Unknown", limit=50, offset=0):
    # Modify the query:
    user_has_been_response = (
        supabase.table("user_has_been")
        .select("id, created_at, coord_id, postImage, postCaption")
        .eq("user_id", target_user_id)
        .order("created_at", desc=True)
        .limit(limit)  # Add limit
        .offset(offset)  # Add offset
        .execute()
    )
    # ... rest of the function
```

Update endpoint to accept query parameters:
```python
@profile_bp.route("/get_user_profile", methods=["GET"])
@token_required
def get_user_profile_route(requester_id, requester_name):
    limit = request.args.get('limit', default=50, type=int)
    offset = request.args.get('offset', default=0, type=int)
    details = fetch_user_details(requester_id, current_nick_name, limit=limit, offset=offset)
    # ...
```

### Frontend Changes (profile.dart)
Implement pagination in `_ProfileScreenState`:

```dart
int _currentOffset = 0;
static const int _pageSize = 50;
bool _hasMore = true;
bool _isLoadingMore = false;

Future<void> _loadMoreActivities() async {
  if (_isLoadingMore || !_hasMore) return;
  
  setState(() => _isLoadingMore = true);
  
  try {
    final profileData = await _apiProvider.getUserProfile(
      limit: _pageSize,
      offset: _currentOffset,
    );
    
    if (profileData == null) return;
    
    final parsedResult = await parseProfileDataInIsolate(profileData);
    
    if (parsedResult.activities.length < _pageSize) {
      _hasMore = false;
    }
    
    setState(() {
      _activities.addAll(parsedResult.activities);
      _moments.addAll(parsedResult.moments);
      _currentOffset += _pageSize;
    });
  } finally {
    setState(() => _isLoadingMore = false);
  }
}
```

Add pagination to ActivitiesTab and MomentsTab using `ListView.builder` with scroll detection.

## Current Optimizations Applied
1. ✅ Isolate-based JSON parsing (prevents main thread blocking)
2. ✅ CachedNetworkImage with memory limits (reduces RAM usage)
3. ✅ ListView.builder usage (only renders visible items)
4. ✅ Cache extent limits (reduces off-screen rendering)

## Next Steps
1. Implement server-side pagination (backend + frontend)
2. Add pull-to-refresh for activities
3. Consider lazy loading for moments grid

