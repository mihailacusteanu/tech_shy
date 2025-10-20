defmodule TechShyWeb.PageLive do
  use TechShyWeb, :live_view

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="min-h-screen flex flex-col items-center justify-center bg-gray-100 p-8">
      <h1 class="text-4xl font-bold text-gray-800 mb-12">
        Welcome to TechShy
      </h1>

      <div class="flex flex-col gap-6 w-full max-w-md">
        <.link
          navigate={~p"/dashboard"}
          class="bg-blue-600 hover:bg-blue-700 text-white font-bold py-6 px-8 rounded-lg text-2xl text-center shadow-lg transition-colors"
        >
          Admin Dashboard
        </.link>

        <.link
          navigate={~p"/tech-shy"}
          class="bg-green-600 hover:bg-green-700 text-white font-bold py-6 px-8 rounded-lg text-2xl text-center shadow-lg transition-colors"
        >
          TechShy Device
        </.link>
      </div>

      <p class="mt-12 text-gray-600 text-center max-w-lg">
        Choose "Admin Dashboard" to send messages to devices, or "TechShy Device" to set up a tablet for receiving messages.
      </p>
    </div>
    """
  end
end
