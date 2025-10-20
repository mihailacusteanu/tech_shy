defmodule TechShyWeb.TechShyMessagesLive do
  use TechShyWeb, :live_view

  alias TechShy.Devices
  alias TechShy.Messages

  @impl true
  def mount(_params, session, socket) do
    device_uuid = session["device_uuid"]

    case Devices.get_by_uuid(device_uuid) do
      nil ->
        # No device found, redirect to pairing
        {:ok, push_navigate(socket, to: ~p"/tech-shy")}

      device ->
        if device.paired_at do
          # Load messages and subscribe to updates
          messages = Messages.list_device_messages(device)

          if connected?(socket) do
            Phoenix.PubSub.subscribe(TechShy.PubSub, "device:#{device.id}")
          end

          # Update last seen
          Devices.update_last_seen(device)

          # Start at the most recent message
          current_index = max(0, length(messages) - 1)

          socket =
            socket
            |> assign(device: device, messages: messages, current_index: current_index)
            |> update_current_message()

          {:ok, socket}
        else
          # Device not paired yet
          {:ok, push_navigate(socket, to: ~p"/tech-shy")}
        end
    end
  end

  @impl true
  def handle_event("next", _params, socket) do
    new_index = min(socket.assigns.current_index + 1, length(socket.assigns.messages) - 1)

    socket =
      socket
      |> assign(current_index: new_index)
      |> update_current_message()

    {:noreply, socket}
  end

  @impl true
  def handle_event("prev", _params, socket) do
    new_index = max(socket.assigns.current_index - 1, 0)

    socket =
      socket
      |> assign(current_index: new_index)
      |> update_current_message()

    {:noreply, socket}
  end

  @impl true
  def handle_info(%{type: :new_message, message: message}, socket) do
    messages = socket.assigns.messages ++ [message]
    new_index = length(messages) - 1  # Move to the new message

    socket =
      socket
      |> assign(messages: messages, current_index: new_index)
      |> update_current_message()

    {:noreply, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="min-h-screen flex flex-col bg-gradient-to-b from-gray-50 to-gray-100">
      <!-- Header -->
      <div class="bg-blue-600 text-white p-6 shadow-lg">
        <div class="max-w-4xl mx-auto flex justify-between items-center">
          <h1 class="text-3xl font-bold">Messages</h1>
          <div class="text-xl">
            <%= if @total_messages > 0 do %>
              <%= @current_index + 1 %> of <%= @total_messages %>
            <% else %>
              No messages
            <% end %>
          </div>
        </div>
      </div>

      <!-- Message Display Area -->
      <div class="flex-1 flex items-center justify-center p-8">
        <%= if @current_message do %>
          <div class="bg-white rounded-2xl shadow-2xl p-12 max-w-4xl w-full">
            <%= if @current_message.type == :text do %>
              <div class="text-4xl text-gray-800 leading-relaxed text-center">
                <%= @current_message.content %>
              </div>
            <% else %>
              <div class="flex items-center justify-center">
                <img
                  src={@current_message.content}
                  alt="Message image"
                  class="max-w-full max-h-[600px] rounded-lg shadow-lg"
                />
              </div>
            <% end %>

            <div class="mt-8 text-gray-500 text-center text-xl">
              <%= Calendar.strftime(@current_message.inserted_at, "%B %d, %Y at %I:%M %p") %>
            </div>
          </div>
        <% else %>
          <div class="bg-white rounded-2xl shadow-xl p-12 max-w-2xl w-full text-center">
            <div class="text-gray-400 text-3xl mb-4">
              <svg class="w-24 h-24 mx-auto mb-6" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M20 13V6a2 2 0 00-2-2H6a2 2 0 00-2 2v7m16 0v5a2 2 0 01-2 2H6a2 2 0 01-2-2v-5m16 0h-2.586a1 1 0 00-.707.293l-2.414 2.414a1 1 0 01-.707.293h-3.172a1 1 0 01-.707-.293l-2.414-2.414A1 1 0 006.586 13H4"></path>
              </svg>
            </div>
            <p class="text-2xl text-gray-600">No messages yet</p>
            <p class="text-xl text-gray-500 mt-4">Messages will appear here when they are sent</p>
          </div>
        <% end %>
      </div>

      <!-- Navigation Controls -->
      <div class="bg-white border-t border-gray-200 p-6 shadow-lg">
        <div class="max-w-4xl mx-auto flex gap-6">
          <button
            phx-click="prev"
            disabled={@current_index == 0 || @total_messages == 0}
            class="flex-1 bg-blue-600 hover:bg-blue-700 disabled:bg-gray-300 disabled:cursor-not-allowed text-white font-bold py-8 px-8 rounded-xl text-3xl transition-colors shadow-lg"
          >
            ← Previous
          </button>

          <button
            phx-click="next"
            disabled={@current_index >= @total_messages - 1 || @total_messages == 0}
            class="flex-1 bg-blue-600 hover:bg-blue-700 disabled:bg-gray-300 disabled:cursor-not-allowed text-white font-bold py-8 px-8 rounded-xl text-3xl transition-colors shadow-lg"
          >
            Next →
          </button>
        </div>
      </div>
    </div>
    """
  end

  defp update_current_message(socket) do
    current_message =
      if socket.assigns.current_index >= 0 and
           socket.assigns.current_index < length(socket.assigns.messages) do
        message = Enum.at(socket.assigns.messages, socket.assigns.current_index)
        # Mark as displayed
        Messages.mark_displayed(message)
        message
      else
        nil
      end

    assign(socket,
      current_message: current_message,
      total_messages: length(socket.assigns.messages)
    )
  end
end
