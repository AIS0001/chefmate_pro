# Backend Logs Integration Guide

## Overview
Your Super Admin Dashboard can now display backend API error logs directly from the `/logs` directory. These are JSON-formatted logs containing all HTTP request/response errors, accessible only to super admin users.

## How It Works

### Log Location
- **Path**: `D:\Development\chefmatePro2\chefmatePro2.0_backend\logs\`
- **Format**: JSON (one log entry per line)
- **File Pattern**: `error-YYYY-MM-DD.log`
- **Example**: `error-2026-03-27.log`

### Log Structure (JSON)
Each log line contains:
```json
{
  "timestamp": "2026-03-27T05:45:24.689Z",
  "statusCode": 200,
  "method": "POST",
  "endpoint": "/api/cloud-agent/print-with-detection?shop_id=3",
  "error": "Error description",
  "shopId": 3,
  "userId": null,
  "responseTime": 698,
  "ip": "::1",
  "userAgent": "Mozilla/5.0..."
}
```

## Backend Components

### 1. File Logger Service (`services/fileLoggerService.js`)
**Updated Functions:**
- `getErrorLogFiles(shop_id, startDate, endDate)` - Reads flat log directory
- `parseJsonLogs(filePath)` - Parses JSON log entries
- `determineSeverity(statusCode)` - Maps HTTP status to severity
  - 500+ = CRITICAL (red)
  - 400-499 = HIGH (orange)
  - 300-399 = MEDIUM (blue)
  - 200-299 = LOW (green)
- `getLogStatistics()` - Returns log files metadata
- `searchErrorLogs()` - Searches parsed JSON entries

**Exports:** All functions are exported for use in controllers.

### 2. Monitoring Controller (`controllers/monitoringSupportController.js`)
**Updated Endpoints:**

#### GET `/super-admin/file-error-logs`
- **Auth**: Super admin only
- **Query Params**:
  - `page` (default: 1)
  - `limit` (default: 20)
  - `date_from` (optional, YYYY-MM-DD)
  - `date_to` (optional, YYYY-MM-DD)
- **Returns**: Paginated list of parsed logs with severity

#### GET `/super-admin/file-log-stats`
- **Auth**: Super admin only
- **Returns**:
  ```json
  {
    "total_files": 5,
    "total_size_mb": 2.34,
    "oldest_log": "2026-03-23",
    "newest_log": "2026-03-27"
  }
  ```

#### GET `/super-admin/file-error-logs/search`
- **Auth**: Super admin only
- **Query Params**:
  - `search_term` (required) - Searches: error, endpoint, statusCode, method
  - `date_from` (optional)
  - `date_to` (optional)
- **Returns**: Matching log entries

## Frontend Components

### Monitoring Dashboard (`src/views/superAdmin/Monitoring.jsx`)

#### Features
1. **File Logs Section** - Shows API error logs from `/logs` directory
2. **Search Capabilities**:
   - Search term (searches in error message, endpoint, method)
   - Date range filtering (from/to dates)
3. **Log Display**:
   - Status code with color coding
   - HTTP method
   - Response time
   - Shop ID
   - Timestamp
4. **Detail View** - Click any log to see:
   - Full endpoint URL
   - Complete error message
   - Request metadata (IP, User Agent)
   - Response time

#### UI Updates
- Removed "Shop ID" from file logs filter (no longer needed)
- Updated log cards to show API error details
- Added proper pagination instead of "Load More"
- Enhanced detail drawer with relevant fields

## Security

### Authentication & Authorization
- All endpoints require valid authentication token
- Super admin middleware enforces `role === 'super_admin'` or `is_super_admin === true`
- Tokens validated via `authMiddleware` and `superAdminAuth`

### Access Control
- Only super admin users can access `/super-admin/file-*` endpoints
- Regular users cannot view backend logs
- Shop owners cannot view other shops' logs

## Usage

### For Super Admin Users

1. **Access Dashboard**
   - Navigate to Super Admin Dashboard
   - Click on "Monitoring" section

2. **View Logs**
   - File logs are loaded automatically on page load
   - Displayed with pagination (20 per page by default)
   - Newest logs appear first

3. **Search Logs**
   - Enter search term (e.g., "404", "/api/shop-list", "POST")
   - Select date range (optional)
   - Click "Search"

4. **View Details**
   - Click on any log card
   - Right-side drawer opens with full information
   - Shows all error details and request metadata

## Database Logs vs File Logs

### Database Error Logs
- Stored in `error_logs` table
- Manually created via API
- Contains structured error information
- Managed separately from file logs

### File Logs (NEW)
- JSON files in `/logs/` directory
- Automatically created by logging middleware
- Contains HTTP request/response data
- Real-time API error tracking

Both can be viewed and managed from the Super Admin Dashboard.

## Troubleshooting

### Logs Not Appearing
1. Check if log files exist: `D:\Development\chefmatePro2\chefmatePro2.0_backend\logs\`
2. Verify file permissions (readable by Node.js process)
3. Check authentication token is valid
4. Ensure user has super_admin role

### Search Not Working
1. Verify search_term is provided
2. Check log file contains matching text
3. Look for errors in browser console
4. Check server logs for API errors

### Performance Issues
1. Reduce date range for search
2. Check log file sizes (may get very large)
3. Consider archiving old logs

## Maintenance

### Log Cleanup
Use the "Clear All Logs" button to:
- Delete all database error logs
- Delete all log files in `/logs/` directory
- **Warning**: This action cannot be undone

### Log Retention
- No automatic cleanup (configure as needed)
- Manual cleanup via dashboard
- Or delete old log files manually

## API Examples

### cURL - Get File Error Logs
```bash
curl -X GET "http://localhost:3000/api/super-admin/file-error-logs?page=1&limit=20" \
  -H "Authorization: Bearer YOUR_TOKEN"
```

### cURL - Search Logs
```bash
curl -X GET "http://localhost:3000/api/super-admin/file-error-logs/search?search_term=404&date_from=2026-03-25&date_to=2026-03-27" \
  -H "Authorization: Bearer YOUR_TOKEN"
```

### cURL - Get Stats
```bash
curl -X GET "http://localhost:3000/api/super-admin/file-log-stats" \
  -H "Authorization: Bearer YOUR_TOKEN"
```

## Next Steps

1. **Test the integration** by accessing the dashboard
2. **Generate test logs** by making API requests with errors
3. **Verify search functionality** works correctly
4. **Monitor performance** with large log files
5. **Configure log rotation** if logs grow too large
