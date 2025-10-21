defmodule TechShyWeb.TechShyLive do
  use TechShyWeb, :live_view
  import TechShyWeb.Gettext

  alias TechShy.Devices

  @impl true
  def mount(_params, session, socket) do
    # Get or create device UUID from session
    device_uuid = get_or_create_device_uuid(session)

    # Register or get existing device
    {:ok, device} = Devices.register_pending_device(device_uuid)

    # Update last seen
    {:ok, device} = Devices.update_last_seen(device)

    # Set locale based on device language
    Gettext.put_locale(TechShyWeb.Gettext, device.language || "en")

    # Store in socket assigns for persistence
    socket = assign(socket, device_uuid: device_uuid, device_pairing_code: device.pairing_code, locale: device.language || "en")

    # Check if already paired
    if device.paired_at do
      {:ok, push_navigate(socket, to: ~p"/tech-shy/messages")}
    else
      # Subscribe to device pairing events via PubSub
      if connected?(socket) do
        Phoenix.PubSub.subscribe(TechShy.PubSub, "device:#{device.id}")
      end

      {:ok, assign(socket, device: device, pairing_code: device.pairing_code)}
    end
  end

  @impl true
  def handle_info(%{type: :device_paired}, socket) do
    # Device was paired, redirect to messages
    {:noreply, push_navigate(socket, to: ~p"/tech-shy/messages")}
  end

  @impl true
  def handle_info(%{type: :language_changed, device: updated_device, language: language}, socket) do
    # Update locale and device when language changes
    Gettext.put_locale(TechShyWeb.Gettext, language)
    # Update device in socket to persist the language change
    {:noreply, assign(socket, device: updated_device, locale: language)}
  end

  @impl true
  def handle_info(_msg, socket) do
    # Ignore other messages
    {:noreply, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="min-h-screen flex flex-col items-center justify-center bg-gradient-to-b from-blue-50 to-blue-100 p-8" phx-hook="WakeLock" id="wake-lock-pairing">
      <div class="bg-white rounded-2xl shadow-2xl p-12 max-w-2xl w-full text-center">
        <h1 class="text-5xl font-bold text-gray-800 mb-8">
          <%= gettext("device_pairing") %>
        </h1>

        <p class="text-2xl text-gray-600 mb-12">
          <%= gettext("pairing_instructions") %>
        </p>

        <div class="bg-blue-600 rounded-xl py-8 px-12 mb-12">
          <div class="text-8xl font-mono font-bold text-white tracking-widest">
            <%= @pairing_code %>
          </div>
        </div>

        <div class="flex items-center justify-center gap-3 text-gray-500">
          <div class="animate-pulse">
            <svg class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24">
              <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 8v4l3 3m6-3a9 9 0 11-18 0 9 9 0 0118 0z"></path>
            </svg>
          </div>
          <p class="text-xl">
            <%= gettext("waiting_for_pairing") %>
          </p>
        </div>

        <div class="mt-8">
          <.link
            navigate={~p"/"}
            class="text-blue-600 hover:text-blue-800 underline text-lg"
          >
            ← Back to Home
          </.link>
        </div>
      </div>
    </div>
    """
  end

  defp get_or_create_device_uuid(session) do
    case session["device_uuid"] do
      nil -> Ecto.UUID.generate()
      uuid -> uuid
    end
  end
end
