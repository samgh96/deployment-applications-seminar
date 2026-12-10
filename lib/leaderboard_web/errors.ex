defmodule LeaderboardWeb.Errors do
  @moduledoc "Maps domain errors to HTTP statuses and human-readable messages."

  def describe(:not_found), do: {:not_found, "not found"}

  def describe(:invalid_board),
    do: {:unprocessable_entity, "board name must be 1-64 characters of letters, digits, _ - ."}

  def describe(:invalid_player),
    do: {:unprocessable_entity, "player name must be 1-64 characters of letters, digits, _ - ."}

  def describe(:invalid_score),
    do: {:unprocessable_entity, "score must be an integer between -2^53 and 2^53"}

  def describe({:missing_param, key}), do: {:bad_request, "missing parameter: #{key}"}
  def describe({:bad_param, key}), do: {:bad_request, "invalid parameter: #{key}"}
  def describe({:redis, _message}), do: {:service_unavailable, "storage unavailable"}
  def describe(_other), do: {:internal_server_error, "internal error"}

  def message(reason), do: reason |> describe() |> elem(1)
end
