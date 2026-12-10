defmodule LeaderboardWeb.Params do
  @moduledoc "Small helpers for pulling typed values out of request/channel params."

  def integer(params, key, default) do
    case Map.get(params, key) do
      nil -> {:ok, default}
      value -> cast_integer(value, key)
    end
  end

  def required_integer(params, key) do
    case Map.get(params, key) do
      nil -> {:error, {:missing_param, key}}
      value -> cast_integer(value, key)
    end
  end

  def required_string(params, key) do
    case Map.get(params, key) do
      nil -> {:error, {:missing_param, key}}
      value when is_binary(value) -> {:ok, value}
      _ -> {:error, {:bad_param, key}}
    end
  end

  defp cast_integer(value, _key) when is_integer(value), do: {:ok, value}

  defp cast_integer(value, key) when is_binary(value) do
    case Integer.parse(value) do
      {int, ""} -> {:ok, int}
      _ -> {:error, {:bad_param, key}}
    end
  end

  defp cast_integer(_value, key), do: {:error, {:bad_param, key}}
end
