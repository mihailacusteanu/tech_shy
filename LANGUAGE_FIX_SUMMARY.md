# Language Persistence Fix

## Problem
When the admin updated the device language from the dashboard:
1. **The event handler wasn't being triggered at all** ❌
2. The language was NOT saved to the database ❌
3. The device didn't update in real-time ❌
4. On page refresh, the old language was shown ❌

## Root Causes

### Issue 0: Parameter Name Mismatch (CRITICAL)
The event handler was looking for `"device-id"` (with hyphen) but Phoenix LiveView converts `phx-value-device-id` to `"device_id"` (with underscore):

```elixir
# BEFORE (broken) - event never matched!
def handle_event("update_device_language", %{"device-id" => device_id, "language" => language}, socket)

# AFTER (fixed) - underscore matches Phoenix's conversion
def handle_event("update_device_language", %{"device_id" => device_id, "language" => language}, socket)
```

This meant the event handler **never matched** when the language dropdown changed, so nothing happened at all!

### Issue 1: Device Not Updated in Socket
The `handle_info` for `:language_changed` only updated the `locale` assign but not the `device` assign:

```elixir
# BEFORE (broken)
def handle_info(%{type: :language_changed, language: language}, socket) do
  Gettext.put_locale(TechShyWeb.Gettext, language)
  {:noreply, assign(socket, locale: language)}  # Only updates locale!
end
```

This meant:
- The `@device` assign still had the old language value
- On page refresh, `mount/3` would read `device.language` from the socket's device, which was stale

### Issue 2: Broadcast Data Not Used
The `Devices.update_language/2` function broadcasts the full updated device:

```elixir
Phoenix.PubSub.broadcast(
  TechShy.PubSub,
  "device:#{device.id}",
  %{type: :language_changed, device: updated_device, language: language}
)
```

But the LiveView's `handle_info` was ignoring the `device` key and only extracting `language`.

### Issue 3: No Forced Re-render
Just calling `Gettext.put_locale/2` doesn't trigger a LiveView re-render. We need to update socket assigns that are referenced in the template.

## Solution

Updated both `TechShyLive` and `TechShyMessagesLive` to:

1. **Extract the full device from the broadcast**:
   ```elixir
   def handle_info(%{type: :language_changed, device: updated_device, language: language}, socket)
   ```

2. **Update both the device and locale assigns**:
   ```elixir
   {:noreply, assign(socket, device: updated_device, locale: language)}
   ```

This ensures:
- ✅ The device in the socket has the updated language
- ✅ On page refresh, the correct language is loaded
- ✅ The UI re-renders immediately with the new language
- ✅ Gettext locale is updated for translations

## Files Changed

1. `/lib/tech_shy_web/live/dashboard_live.ex` (lines 114, 136) - **Fixed parameter names**
2. `/lib/tech_shy_web/live/tech_shy_live.ex` (line 44-48) - **Fixed handle_info**
3. `/lib/tech_shy_web/live/tech_shy_messages_live.ex` (line 302-307) - **Fixed handle_info**

## Testing

All 172 tests pass ✅

### Manual Testing Steps

1. **Start the server**: `mix phx.server`
2. **Open two browser windows**:
   - Window 1: Admin dashboard at `http://localhost:4000/dashboard`
   - Window 2: Device view at `http://localhost:4000/tech-shy`
3. **Pair the device**:
   - Copy the 6-digit code from Window 2
   - Enter it in Window 1's "Pair New Device" form
   - Select "Romanian (Română)" as the language
   - Click "Pair Device"
4. **Verify real-time update**:
   - Window 2 should redirect to `/tech-shy/messages`
   - The UI should immediately show Romanian text (e.g., "Mesaje" instead of "Messages")
5. **Verify persistence**:
   - Refresh Window 2 (F5)
   - The Romanian language should persist (not revert to English)
6. **Test language switching**:
   - In Window 1, find the paired device in "Your Devices"
   - Change the language dropdown from "Romanian" to "English"
   - Window 2 should immediately update to show English text
   - Refresh Window 2 - English should persist

### Expected Behavior

- ✅ Language changes apply immediately without page refresh
- ✅ Language persists after page refresh
- ✅ All UI text updates to the selected language
- ✅ Both pairing screen and messages screen respect the language setting

## Technical Details

### PubSub Flow

1. Admin changes language in dashboard
2. `DashboardLive.handle_event("update_device_language", ...)` calls `Devices.update_language/2`
3. `Devices.update_language/2` updates database and broadcasts:
   ```elixir
   %{type: :language_changed, device: updated_device, language: "ro"}
   ```
4. Device LiveView receives broadcast via `handle_info/2`
5. Device updates `@device` and `@locale` assigns
6. LiveView re-renders with new language
7. Gettext translations use the new locale

### Why This Works

- **Immediate update**: Updating socket assigns triggers LiveView diff and re-render
- **Persistence**: The `@device` assign now has the correct language, so `mount/3` loads it correctly on refresh
- **Translations**: `Gettext.put_locale/2` ensures all `gettext/1` calls use the new language
- **No race conditions**: PubSub ensures all connected clients receive the update simultaneously
