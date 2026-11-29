defmodule LeaderboardWeb.ErrorHTML do
  @moduledoc "Plain-text error pages for browser requests (e.g. 404)."

  def render(template, _assigns) do
    Phoenix.Controller.status_message_from_template(template)
  end
end
