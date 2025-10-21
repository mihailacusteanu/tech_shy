defmodule TechShyWeb.Helpers.DateTimeHelperTest do
  use ExUnit.Case, async: true
  
  import TechShyWeb.Helpers.DateTimeHelper
  
  describe "format_datetime/2" do
    test "formats datetime in English" do
      datetime = ~U[2025-01-15 15:45:00Z]
      # UTC 15:45 + 3 hours = 18:45 Bucharest time = 6:45 PM
      assert format_datetime(datetime, "en") == "January 15, 2025 at 6:45 PM"
    end
    
    test "formats datetime in Romanian" do
      datetime = ~U[2025-01-15 15:45:00Z]
      # UTC 15:45 + 3 hours = 18:45 Bucharest time
      assert format_datetime(datetime, "ro") == "15 ianuarie 2025 la 18:45"
    end
    
    test "handles midnight in English" do
      datetime = ~U[2025-01-15 00:30:00Z]
      # UTC 00:30 + 3 hours = 03:30 Bucharest time = 3:30 AM
      assert format_datetime(datetime, "en") == "January 15, 2025 at 3:30 AM"
    end
    
    test "handles noon in English" do
      datetime = ~U[2025-01-15 12:00:00Z]
      # UTC 12:00 + 3 hours = 15:00 Bucharest time = 3:00 PM
      assert format_datetime(datetime, "en") == "January 15, 2025 at 3:00 PM"
    end
    
    test "handles all Romanian months" do
      months = [
        {1, "ianuarie"}, {2, "februarie"}, {3, "martie"}, {4, "aprilie"},
        {5, "mai"}, {6, "iunie"}, {7, "iulie"}, {8, "august"},
        {9, "septembrie"}, {10, "octombrie"}, {11, "noiembrie"}, {12, "decembrie"}
      ]
      
      for {month, month_name} <- months do
        datetime = DateTime.new!(~D[2025-01-01], ~T[15:00:00], "Etc/UTC")
        |> Map.put(:month, month)
        
        result = format_datetime(datetime, "ro")
        assert result =~ month_name
      end
    end
  end
  
  describe "format_relative_time/3" do
    test "formats 'just now' in English" do
      now = ~U[2025-01-15 15:45:30Z]
      datetime = ~U[2025-01-15 15:45:00Z]
      assert format_relative_time(datetime, now, "en") == "just now"
    end
    
    test "formats 'chiar acum' in Romanian" do
      now = ~U[2025-01-15 15:45:30Z]
      datetime = ~U[2025-01-15 15:45:00Z]
      assert format_relative_time(datetime, now, "ro") == "chiar acum"
    end
    
    test "formats minutes ago in English" do
      now = ~U[2025-01-15 15:45:00Z]
      datetime = ~U[2025-01-15 15:40:00Z]
      assert format_relative_time(datetime, now, "en") == "5 minutes ago"
    end
    
    test "formats minutes ago in Romanian" do
      now = ~U[2025-01-15 15:45:00Z]
      datetime = ~U[2025-01-15 15:40:00Z]
      assert format_relative_time(datetime, now, "ro") == "acum 5 minute"
    end
    
    test "formats 1 minute ago in English" do
      now = ~U[2025-01-15 15:45:00Z]
      datetime = ~U[2025-01-15 15:44:00Z]
      assert format_relative_time(datetime, now, "en") == "1 minute ago"
    end
    
    test "formats 1 minute ago in Romanian" do
      now = ~U[2025-01-15 15:45:00Z]
      datetime = ~U[2025-01-15 15:44:00Z]
      assert format_relative_time(datetime, now, "ro") == "acum 1 minut"
    end
    
    test "formats hours ago in English" do
      now = ~U[2025-01-15 15:45:00Z]
      datetime = ~U[2025-01-15 13:45:00Z]
      assert format_relative_time(datetime, now, "en") == "2 hours ago"
    end
    
    test "formats hours ago in Romanian" do
      now = ~U[2025-01-15 15:45:00Z]
      datetime = ~U[2025-01-15 13:45:00Z]
      assert format_relative_time(datetime, now, "ro") == "acum 2 ore"
    end
    
    test "formats 1 hour ago in Romanian" do
      now = ~U[2025-01-15 15:45:00Z]
      datetime = ~U[2025-01-15 14:45:00Z]
      assert format_relative_time(datetime, now, "ro") == "acum o oră"
    end
    
    test "formats yesterday in English" do
      now = ~U[2025-01-16 15:45:00Z]
      datetime = ~U[2025-01-15 15:45:00Z]
      assert format_relative_time(datetime, now, "en") == "yesterday"
    end
    
    test "formats yesterday in Romanian" do
      now = ~U[2025-01-16 15:45:00Z]
      datetime = ~U[2025-01-15 15:45:00Z]
      assert format_relative_time(datetime, now, "ro") == "ieri"
    end
    
    test "formats days ago in English" do
      now = ~U[2025-01-20 15:45:00Z]
      datetime = ~U[2025-01-15 15:45:00Z]
      assert format_relative_time(datetime, now, "en") == "5 days ago"
    end
    
    test "formats days ago in Romanian" do
      now = ~U[2025-01-20 15:45:00Z]
      datetime = ~U[2025-01-15 15:45:00Z]
      assert format_relative_time(datetime, now, "ro") == "acum 5 zile"
    end
    
    test "formats multiple days ago in Romanian (>2 days)" do
      now = ~U[2025-01-25 15:45:00Z]
      datetime = ~U[2025-01-15 13:45:00Z]
      assert format_relative_time(datetime, now, "ro") == "acum 10 zile"
    end
  end
end
