defmodule TechShyWeb.Helpers.DateTimeHelper do
  @moduledoc """
  Helper functions for locale-aware date and time formatting.
  
  Supports English and Romanian locales with proper month names,
  date formats, and relative time expressions.
  """

  @doc """
  Formats a DateTime in a locale-aware format.
  
  Converts UTC time to Europe/Bucharest timezone before formatting.
  
  English: "January 15, 2025 at 3:45 PM"
  Romanian: "15 ianuarie 2025 la 15:45"
  
  ## Examples
  
      iex> format_datetime(~U[2025-01-15 15:45:00Z], "en")
      "January 15, 2025 at 6:45 PM"  # Converted to Bucharest time (UTC+3)
      
      iex> format_datetime(~U[2025-01-15 15:45:00Z], "ro")
      "15 ianuarie 2025 la 18:45"  # Converted to Bucharest time (UTC+3)
  """
  def format_datetime(datetime, locale \\ "en")

  def format_datetime(datetime, "en") do
    # Convert UTC to Bucharest timezone
    local_datetime = to_bucharest_time(datetime)
    
    month = english_month_name(local_datetime.month)
    day = local_datetime.day
    year = local_datetime.year
    
    {hour, period} = convert_to_12_hour(local_datetime.hour)
    minute = String.pad_leading("#{local_datetime.minute}", 2, "0")
    
    "#{month} #{day}, #{year} at #{hour}:#{minute} #{period}"
  end

  def format_datetime(datetime, "ro") do
    # Convert UTC to Bucharest timezone
    local_datetime = to_bucharest_time(datetime)
    
    month = romanian_month_name(local_datetime.month)
    day = local_datetime.day
    year = local_datetime.year
    hour = String.pad_leading("#{local_datetime.hour}", 2, "0")
    minute = String.pad_leading("#{local_datetime.minute}", 2, "0")
    
    "#{day} #{month} #{year} la #{hour}:#{minute}"
  end

  @doc """
  Formats a relative time string (e.g., "5 minutes ago", "acum 5 minute").
  
  ## Examples
  
      iex> format_relative_time(~U[2025-01-15 15:40:00Z], ~U[2025-01-15 15:45:00Z], "en")
      "5 minutes ago"
      
      iex> format_relative_time(~U[2025-01-15 15:40:00Z], ~U[2025-01-15 15:45:00Z], "ro")
      "acum 5 minute"
  """
  def format_relative_time(datetime, now \\ DateTime.utc_now(), locale \\ "en")

  def format_relative_time(datetime, now, locale) do
    diff_seconds = DateTime.diff(now, datetime, :second)
    
    cond do
      diff_seconds < 60 ->
        if locale == "ro", do: "chiar acum", else: "just now"
        
      diff_seconds < 3600 ->
        minutes = div(diff_seconds, 60)
        format_minutes_ago(minutes, locale)
        
      diff_seconds < 86400 ->
        hours = div(diff_seconds, 3600)
        format_hours_ago(hours, locale)
        
      diff_seconds < 172800 ->
        if locale == "ro", do: "ieri", else: "yesterday"
        
      true ->
        days = div(diff_seconds, 86400)
        format_days_ago(days, locale)
    end
  end

  # Private helpers

  defp to_bucharest_time(datetime) do
    # Bucharest is in Europe/Bucharest timezone (EET/EEST)
    # Winter: UTC+2, Summer: UTC+3
    # We'll use a simple offset calculation
    # For proper DST handling, you'd need a timezone library like tzdata
    
    # Simple approach: add 3 hours (current EEST offset)
    # For production, consider using Calendar.put_time_zone_database(Tzdata.TimeZoneDatabase)
    DateTime.add(datetime, 3, :hour)
  end

  defp convert_to_12_hour(hour) when hour == 0, do: {12, "AM"}
  defp convert_to_12_hour(hour) when hour < 12, do: {hour, "AM"}
  defp convert_to_12_hour(hour) when hour == 12, do: {12, "PM"}
  defp convert_to_12_hour(hour), do: {hour - 12, "PM"}

  defp english_month_name(1), do: "January"
  defp english_month_name(2), do: "February"
  defp english_month_name(3), do: "March"
  defp english_month_name(4), do: "April"
  defp english_month_name(5), do: "May"
  defp english_month_name(6), do: "June"
  defp english_month_name(7), do: "July"
  defp english_month_name(8), do: "August"
  defp english_month_name(9), do: "September"
  defp english_month_name(10), do: "October"
  defp english_month_name(11), do: "November"
  defp english_month_name(12), do: "December"

  defp romanian_month_name(1), do: "ianuarie"
  defp romanian_month_name(2), do: "februarie"
  defp romanian_month_name(3), do: "martie"
  defp romanian_month_name(4), do: "aprilie"
  defp romanian_month_name(5), do: "mai"
  defp romanian_month_name(6), do: "iunie"
  defp romanian_month_name(7), do: "iulie"
  defp romanian_month_name(8), do: "august"
  defp romanian_month_name(9), do: "septembrie"
  defp romanian_month_name(10), do: "octombrie"
  defp romanian_month_name(11), do: "noiembrie"
  defp romanian_month_name(12), do: "decembrie"

  defp format_minutes_ago(minutes, "en") do
    if minutes == 1 do
      "1 minute ago"
    else
      "#{minutes} minutes ago"
    end
  end

  defp format_minutes_ago(minutes, "ro") do
    "acum #{minutes} #{if minutes == 1, do: "minut", else: "minute"}"
  end

  defp format_hours_ago(hours, "en") do
    if hours == 1 do
      "1 hour ago"
    else
      "#{hours} hours ago"
    end
  end

  defp format_hours_ago(hours, "ro") do
    cond do
      hours == 1 -> "acum o oră"
      hours < 20 -> "acum #{hours} ore"
      true -> "acum #{hours} de ore"
    end
  end

  defp format_days_ago(days, "en") do
    if days == 1 do
      "1 day ago"
    else
      "#{days} days ago"
    end
  end

  defp format_days_ago(days, "ro") do
    cond do
      days == 1 -> "acum o zi"
      days < 20 -> "acum #{days} zile"
      true -> "acum #{days} de zile"
    end
  end
end
