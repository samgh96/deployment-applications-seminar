defmodule LeaderboardWeb.ErrorJSON do
  @moduledoc "Renders errors raised outside the fallback controller (e.g. unknown routes)."

  def render(template, _assigns) do
    %{errors: %{detail: Phoenix.Controller.status_message_from_template(template)}}
  end
end
