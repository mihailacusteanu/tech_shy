defmodule TechShyWeb.TechShyMessagesLive do
  use TechShyWeb, :live_view
  import TechShyWeb.Gettext
  import TechShyWeb.Helpers.DateTimeHelper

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
          # Set locale based on device language
          Gettext.put_locale(TechShyWeb.Gettext, device.language || "en")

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
            |> assign(
              device: device,
              messages: messages,
              current_index: current_index,
              current_chunk: 0,
              active_tab: :messages,
              chunk_size: 200,  # Default until JavaScript calculates it
              call_state: :idle,
              incoming_call: false,
              locale: device.language || "en"
            )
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
    # Update last seen
    Devices.update_last_seen(socket.assigns.device)

    # Check if we're viewing a text message with chunks
    current_message = Enum.at(socket.assigns.messages, socket.assigns.current_index)

    if current_message && current_message.type == :text do
      chunks = chunk_text(current_message.content, socket.assigns.chunk_size)
      total_chunks = length(chunks)

      # If there are more chunks to show in the current message
      if socket.assigns.current_chunk < total_chunks - 1 do
        socket = assign(socket, current_chunk: socket.assigns.current_chunk + 1)
        {:noreply, socket}
      else
        # Move to next message and reset chunk
        new_index = min(socket.assigns.current_index + 1, length(socket.assigns.messages) - 1)

        socket =
          socket
          |> assign(current_index: new_index, current_chunk: 0)
          |> update_current_message()

        {:noreply, socket}
      end
    else
      # For images, just move to next message
      new_index = min(socket.assigns.current_index + 1, length(socket.assigns.messages) - 1)

      socket =
        socket
        |> assign(current_index: new_index, current_chunk: 0)
        |> update_current_message()

      {:noreply, socket}
    end
  end

  @impl true
  def handle_event("prev", _params, socket) do
    # Update last seen
    Devices.update_last_seen(socket.assigns.device)

    # Check if we're viewing a text message with chunks
    if socket.assigns.current_chunk > 0 do
      # Go to previous chunk in same message
      socket = assign(socket, current_chunk: socket.assigns.current_chunk - 1)
      {:noreply, socket}
    else
      # Move to previous message and go to its last chunk
      new_index = max(socket.assigns.current_index - 1, 0)

      # Get the previous message to determine its last chunk
      prev_message = Enum.at(socket.assigns.messages, new_index)
      last_chunk = if prev_message && prev_message.type == :text do
        chunks = chunk_text(prev_message.content, socket.assigns.chunk_size)
        length(chunks) - 1
      else
        0
      end

      socket =
        socket
        |> assign(current_index: new_index, current_chunk: last_chunk)
        |> update_current_message()

      {:noreply, socket}
    end
  end

  @impl true
  def handle_event("switch_tab", %{"tab" => tab}, socket) do
    active_tab = String.to_existing_atom(tab)
    {:noreply, assign(socket, active_tab: active_tab)}
  end

  @impl true
  def handle_event("update_chunk_size", %{"chunk_size" => chunk_size}, socket) do
    {:noreply, assign(socket, chunk_size: chunk_size)}
  end

  @impl true
  def handle_event("start_video_call", _params, socket) do
    socket =
      socket
      |> assign(call_state: :calling)
      |> push_event("start_call", %{})

    {:noreply, socket}
  end

  @impl true
  def handle_event("accept_call", _params, socket) do
    # Set call_state to :calling immediately so video elements appear in DOM
    # This is critical for mobile audio unlock - video elements must exist!
    socket =
      socket
      |> assign(incoming_call: false, call_state: :calling)
      |> push_event("accept_call", %{})

    {:noreply, socket}
  end

  @impl true
  def handle_event("reject_call", _params, socket) do
    socket =
      socket
      |> assign(call_state: :idle, incoming_call: false)
      |> push_event("reject_call", %{})

    {:noreply, socket}
  end

  @impl true
  def handle_event("end_video_call", _params, socket) do
    socket =
      socket
      |> assign(call_state: :idle, incoming_call: false)
      |> push_event("end_call", %{})

    {:noreply, socket}
  end

  @impl true
  def handle_event("call_error", %{"error" => error}, socket) do
    {:noreply, assign(socket, call_state: :idle, incoming_call: false) |> put_flash(:error, "Call error: #{error}")}
  end

  @impl true
  def handle_event("call_connected", _params, socket) do
    {:noreply, assign(socket, call_state: :connected)}
  end

  @impl true
  def handle_event("call_disconnected", _params, socket) do
    {:noreply, assign(socket, call_state: :idle, incoming_call: false)}
  end

  @impl true
  def handle_info(%{type: :new_message, message: message}, socket) do
    messages = socket.assigns.messages ++ [message]
    new_index = length(messages) - 1  # Move to the new message

    socket =
      socket
      |> assign(messages: messages, current_index: new_index, current_chunk: 0)
      |> update_current_message()

    {:noreply, socket}
  end

  @impl true
  def handle_info(%{type: :message_status_updated, message: _updated_message}, socket) do
    # Ignore status updates on the tablet side - we already update the message
    # when marking it as displayed in update_current_message/1
    {:noreply, socket}
  end

  @impl true
  def handle_info(%{type: :message_deleted, message_id: message_id}, socket) do
    # Find the deleted message to get its image URL for cache cleanup
    deleted_message = Enum.find(socket.assigns.messages, fn msg -> msg.id == message_id end)

    # Remove deleted message from the list
    messages = Enum.reject(socket.assigns.messages, fn msg -> msg.id == message_id end)

    # Adjust current_index if needed
    new_index =
      cond do
        length(messages) == 0 -> 0
        socket.assigns.current_index >= length(messages) -> length(messages) - 1
        true -> socket.assigns.current_index
      end

    socket =
      socket
      |> assign(messages: messages, current_index: new_index, current_chunk: 0)
      |> update_current_message()

    # If deleted message was an image, clear it from browser cache
    socket =
      if deleted_message && deleted_message.type == :image do
        push_event(socket, "clear_image_cache", %{url: deleted_message.content})
      else
        socket
      end

    {:noreply, socket}
  end

  @impl true
  def handle_info(%{type: :message_restored, message: _message}, socket) do
    # Reload all messages to get the restored message in the correct order
    messages = TechShy.Messages.list_device_messages(socket.assigns.device)
    new_index = max(0, length(messages) - 1)

    socket =
      socket
      |> assign(messages: messages, current_index: new_index, current_chunk: 0)
      |> update_current_message()

    {:noreply, socket}
  end

  @impl true
  def handle_info({:incoming_call, _payload}, socket) do
    # Automatically switch to video call tab so user sees the incoming call
    {:noreply, assign(socket, incoming_call: true, active_tab: :video_call)}
  end

  @impl true
  def handle_info({:call_accepted, _payload}, socket) do
    # Tablet initiated call was accepted
    {:noreply, assign(socket, call_state: :connected)}
  end

  @impl true
  def handle_info({:call_rejected, _payload}, socket) do
    {:noreply, assign(socket, call_state: :idle) |> put_flash(:error, "Call was rejected")}
  end

  @impl true
  def handle_info({:call_ended, _payload}, socket) do
    {:noreply, assign(socket, call_state: :idle, incoming_call: false)}
  end

  @impl true
  def handle_info({:call_connected, _payload}, socket) do
    {:noreply, assign(socket, call_state: :connected)}
  end

  @impl true
  def handle_info({:call_disconnected, _payload}, socket) do
    {:noreply, assign(socket, call_state: :idle, incoming_call: false)}
  end

  @impl true
  def handle_info({:call_error, %{error: error}}, socket) do
    {:noreply, assign(socket, call_state: :idle, incoming_call: false) |> put_flash(:error, "Call error: #{error}")}
  end

  @impl true
  def handle_info(%{type: :language_changed, device: updated_device, language: language}, socket) do
    # Update locale and device when language changes
    Gettext.put_locale(TechShyWeb.Gettext, language)
    
    # Update device in socket to persist the language change
    socket = assign(socket, device: updated_device, locale: language)
    
    # Force a full page reload to re-render with new locale
    # This is necessary because gettext translations are compiled into the template
    socket = push_navigate(socket, to: ~p"/tech-shy/messages")
    
    {:noreply, socket}
  end

  @impl true
  def handle_info(_msg, socket) do
    # Ignore other PubSub messages
    {:noreply, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div
      class="fixed inset-0 flex flex-col bg-gradient-to-b from-gray-50 to-gray-100 overflow-hidden"
      phx-hook="DynamicChunking"
      id="dynamic-chunking-container"
    >
      <div phx-hook="WakeLock" id="wake-lock-container" class="contents"></div>
      <div phx-hook="CacheManager" id="cache-manager" class="contents"></div>
      <!-- Header with Tabs -->
      <div class="bg-blue-600 text-white shadow-lg flex-shrink-0">
        <!-- Tab Navigation -->
        <div class="flex">
          <button
            phx-click="switch_tab"
            phx-value-tab="messages"
            class={[
              "flex-1 py-4 px-6 text-xl font-semibold transition-colors flex items-center justify-center gap-3",
              if(@active_tab == :messages,
                do: "bg-blue-600 border-b-8 border-red-500",
                else: "bg-blue-800 hover:bg-blue-700"
              )
            ]}
          >
            <span><%= gettext("tab_messages") %></span>
            <%= if @total_messages > 0 do %>
              <span class="text-lg opacity-90">(<%= @current_index + 1 %> of <%= @total_messages %>)</span>
            <% end %>
          </button>
          <button
            phx-click="switch_tab"
            phx-value-tab="video_call"
            class={[
              "flex-1 py-4 px-6 text-xl font-semibold transition-colors",
              if(@active_tab == :video_call,
                do: "bg-blue-600 border-b-8 border-red-500",
                else: "bg-blue-800 hover:bg-blue-700"
              )
            ]}
          >
            <%= gettext("tab_video_call") %>
          </button>
        </div>
      </div>

      <!-- Tab Content -->
      <%= if @active_tab == :messages do %>
        <!-- Message Display Area -->
        <div class="flex-1 flex items-center justify-center p-2 overflow-hidden">
          <%= if @current_message do %>
          <div class="bg-white rounded-2xl shadow-2xl p-6 w-full h-full max-h-full flex flex-col overflow-hidden">
            <%= if @current_message.type == :text do %>
              <div class="text-display-area text-4xl text-gray-800 leading-relaxed text-center flex-1 flex items-center justify-center overflow-auto">
                <div class="p-4 break-words w-full">
                  <%= get_current_chunk(@current_message.content, @current_chunk, @chunk_size) %>
                </div>
              </div>
            <% else %>
              <div class="flex-1 flex items-center justify-center overflow-hidden">
                <img
                  phx-hook="CacheImage"
                  id={"cached-image-#{@current_message.id}"}
                  data-url={get_image_url(@current_message.content)}
                  alt="Message image"
                  class="max-w-full max-h-full object-contain rounded-lg shadow-lg"
                />
              </div>
            <% end %>

            <div class="mt-4 text-gray-500 text-center text-lg flex-shrink-0">
              <%= format_datetime(@current_message.inserted_at, @locale) %>
            </div>
          </div>
        <% else %>
          <div class="bg-white rounded-2xl shadow-xl p-8 max-w-2xl w-full text-center">
            <div class="text-gray-400 text-3xl mb-4">
              <svg class="w-20 h-20 mx-auto mb-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M20 13V6a2 2 0 00-2-2H6a2 2 0 00-2 2v7m16 0v5a2 2 0 01-2 2H6a2 2 0 01-2-2v-5m16 0h-2.586a1 1 0 00-.707.293l-2.414 2.414a1 1 0 01-.707.293h-3.172a1 1 0 01-.707-.293l-2.414-2.414A1 1 0 006.586 13H4"></path>
              </svg>
            </div>
            <p class="text-2xl text-gray-600"><%= gettext("no_messages_yet") %></p>
          </div>
          <% end %>
        </div>

        <!-- Navigation Controls -->
        <div class="bg-white border-t border-gray-200 p-4 shadow-lg flex-shrink-0">
          <div class="max-w-4xl mx-auto flex gap-4">
            <button
              phx-click="prev"
              disabled={@total_messages == 0 || (@current_index == 0 && @current_chunk == 0)}
              class="flex-1 bg-blue-600 hover:bg-blue-700 disabled:bg-gray-300 disabled:cursor-not-allowed text-white font-bold py-6 px-6 rounded-xl text-2xl transition-colors shadow-lg"
            >
              ← <%= gettext("button_previous") %>
            </button>

            <button
              phx-click="next"
              disabled={@total_messages == 0 || is_at_last_chunk(@current_message, @current_index, @current_chunk, @total_messages, @chunk_size)}
              class="flex-1 bg-blue-600 hover:bg-blue-700 disabled:bg-gray-300 disabled:cursor-not-allowed text-white font-bold py-6 px-6 rounded-xl text-2xl transition-colors shadow-lg"
            >
              <%= gettext("button_next") %> →
            </button>
          </div>
        </div>
      <% else %>
        <!-- Video Call Tab Content -->
        <div
          class="flex-1 flex items-center justify-center p-4 overflow-hidden"
          phx-hook="VideoCall"
          id="video-call-container"
          data-device-id={@device.id}
          data-device-uuid={@device.uuid}
          data-is-admin="false"
        >
          <%= if @incoming_call && @call_state == :idle do %>
            <!-- Incoming Call Overlay -->
            <div class="fixed inset-0 bg-black bg-opacity-90 z-50 flex items-center justify-center">
              <div class="bg-white rounded-3xl shadow-2xl p-12 max-w-2xl w-full text-center">
                <div class="text-blue-600 mb-8">
                  <svg
                    class="w-40 h-40 mx-auto mb-6 animate-pulse"
                    fill="none"
                    stroke="currentColor"
                    viewBox="0 0 24 24"
                  >
                    <path
                      stroke-linecap="round"
                      stroke-linejoin="round"
                      stroke-width="2"
                      d="M15 10l4.553-2.276A1 1 0 0121 8.618v6.764a1 1 0 01-1.447.894L15 14M5 18h8a2 2 0 002-2V8a2 2 0 00-2-2H5a2 2 0 00-2 2v8a2 2 0 002 2z"
                    />
                  </svg>
                </div>
                <h3 class="text-6xl font-bold text-gray-800 mb-4"><%= gettext("incoming_call") %></h3>
                <p class="text-3xl text-gray-600 mb-12"><%= gettext("family_is_calling") %></p>

                <div class="flex gap-8 justify-center">
                  <button
                    phx-click="reject_call"
                    class="bg-red-600 hover:bg-red-700 text-white font-bold text-3xl py-8 px-16 rounded-2xl transition-colors shadow-xl"
                  >
                    <div class="flex items-center gap-4">
                      <svg class="w-12 h-12" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                        <path
                          stroke-linecap="round"
                          stroke-linejoin="round"
                          stroke-width="2"
                          d="M6 18L18 6M6 6l12 12"
                        />
                      </svg>
                      <span><%= gettext("button_reject") %></span>
                    </div>
                  </button>

                  <button
                    phx-click="accept_call"
                    class="bg-green-600 hover:bg-green-700 text-white font-bold text-3xl py-8 px-16 rounded-2xl transition-colors shadow-xl"
                  >
                    <div class="flex items-center gap-4">
                      <svg class="w-12 h-12" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                        <path
                          stroke-linecap="round"
                          stroke-linejoin="round"
                          stroke-width="2"
                          d="M5 13l4 4L19 7"
                        />
                      </svg>
                      <span><%= gettext("button_accept") %></span>
                    </div>
                  </button>
                </div>
              </div>
            </div>
          <% end %>

          <%= if @call_state != :idle do %>
            <!-- Active Call - Full Screen Video -->
            <div class="fixed inset-0 bg-black z-40">
              <!-- Remote Video (Full Screen) -->
              <video
                id="remote-video"
                autoplay
                playsinline
                webkit-playsinline
                x5-playsinline
                class="w-full h-full object-cover"
              ></video>

              <!-- Local Video (Picture-in-Picture) -->
              <div class="absolute top-8 right-8 w-72 h-54 bg-gray-800 rounded-2xl overflow-hidden shadow-2xl border-4 border-white">
                <video
                  id="local-video"
                  autoplay
                  playsinline
                  muted
                  class="w-full h-full object-cover"
                ></video>
              </div>

              <!-- Call Status Indicator -->
              <div class="absolute top-8 left-8 bg-black bg-opacity-70 text-white px-6 py-3 rounded-xl">
                <%= case @call_state do %>
                  <% :calling -> %>
                    <div class="flex items-center gap-3">
                      <div class="w-4 h-4 bg-yellow-500 rounded-full animate-pulse"></div>
                      <span class="text-2xl"><%= gettext("call_status_calling") %></span>
                    </div>
                  <% :connected -> %>
                    <div class="flex items-center gap-3">
                      <div class="w-4 h-4 bg-green-500 rounded-full"></div>
                      <span class="text-2xl"><%= gettext("call_status_connected") %></span>
                    </div>
                  <% _ -> %>
                    <span class="text-2xl"><%= gettext("call_status_idle") %></span>
                <% end %>
              </div>

              <!-- End Call Button (Large and Accessible) -->
              <div class="absolute bottom-12 left-1/2 transform -translate-x-1/2">
                <button
                  phx-click="end_video_call"
                  class="bg-red-600 hover:bg-red-700 text-white font-bold text-3xl py-8 px-16 rounded-full transition-colors shadow-2xl"
                >
                  <div class="flex items-center gap-4">
                    <svg class="w-10 h-10" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                      <path
                        stroke-linecap="round"
                        stroke-linejoin="round"
                        stroke-width="2"
                        d="M6 18L18 6M6 6l12 12"
                      />
                    </svg>
                    <span><%= gettext("button_end_call") %></span>
                  </div>
                </button>
              </div>
            </div>
          <% else %>
            <!-- Idle State - Show Call Button -->
            <%= if !@incoming_call do %>
              <div class="bg-white rounded-3xl shadow-2xl p-12 max-w-4xl w-full text-center">
                <div class="text-gray-400 mb-10">
                  <svg
                    class="w-40 h-40 mx-auto mb-8"
                    fill="none"
                    stroke="currentColor"
                    viewBox="0 0 24 24"
                  >
                    <path
                      stroke-linecap="round"
                      stroke-linejoin="round"
                      stroke-width="2"
                      d="M15 10l4.553-2.276A1 1 0 0121 8.618v6.764a1 1 0 01-1.447.894L15 14M5 18h8a2 2 0 002-2V8a2 2 0 00-2-2H5a2 2 0 00-2 2v8a2 2 0 002 2z"
                    />
                  </svg>
                </div>
                <h3 class="text-6xl font-bold text-gray-700 mb-6"><%= gettext("tab_video_call") %></h3>
                <p class="text-3xl text-gray-600 mb-12"><%= gettext("call_your_family") %></p>

                <button
                  phx-click="start_video_call"
                  class="bg-green-600 hover:bg-green-700 text-white font-bold text-4xl py-10 px-20 rounded-2xl transition-colors shadow-2xl"
                >
                  <div class="flex items-center gap-6">
                    <svg class="w-14 h-14" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                      <path
                        stroke-linecap="round"
                        stroke-linejoin="round"
                        stroke-width="2"
                        d="M15 10l4.553-2.276A1 1 0 0121 8.618v6.764a1 1 0 01-1.447.894L15 14M5 18h8a2 2 0 002-2V8a2 2 0 00-2-2H5a2 2 0 00-2 2v8a2 2 0 002 2z"
                      />
                    </svg>
                    <span><%= gettext("button_call_family") %></span>
                  </div>
                </button>
              </div>
            <% end %>
          <% end %>
        </div>
      <% end %>
    </div>
    """
  end

  defp update_current_message(socket) do
    {current_message, updated_messages} =
      if socket.assigns.current_index >= 0 and
           socket.assigns.current_index < length(socket.assigns.messages) do
        message = Enum.at(socket.assigns.messages, socket.assigns.current_index)

        # Mark as displayed and get updated message
        {:ok, updated_message} = Messages.mark_displayed(message)

        # Broadcast status update to dashboard
        Phoenix.PubSub.broadcast(
          TechShy.PubSub,
          "device:#{socket.assigns.device.id}",
          %{type: :message_status_updated, message: updated_message}
        )

        # Update the message in the list
        updated_messages =
          List.update_at(socket.assigns.messages, socket.assigns.current_index, fn _ ->
            updated_message
          end)

        {updated_message, updated_messages}
      else
        {nil, socket.assigns.messages}
      end

    assign(socket,
      current_message: current_message,
      messages: updated_messages,
      total_messages: length(updated_messages)
    )
  end

  # Chunk text into smaller pieces that fit on screen
  # The chunk size is dynamically calculated by JavaScript based on display dimensions
  # Breaks at word boundaries to avoid cutting words in half
  defp chunk_text(text, chunk_size) do
    words = String.split(text, ~r/\s+/, include_captures: true)

    words
    |> Enum.reduce({[], ""}, fn word, {chunks, current_chunk} ->
      potential_chunk = current_chunk <> word

      if String.length(potential_chunk) <= chunk_size do
        # Word fits in current chunk
        {chunks, potential_chunk}
      else
        if current_chunk == "" do
          # Single word is longer than chunk_size, have to break it
          {chunks ++ [word], ""}
        else
          # Start new chunk with this word
          {chunks ++ [String.trim_trailing(current_chunk)], word}
        end
      end
    end)
    |> then(fn {chunks, last_chunk} ->
      if last_chunk != "", do: chunks ++ [String.trim_trailing(last_chunk)], else: chunks
    end)
    |> Enum.reject(&(&1 == ""))
  end

  # Get the current chunk of text to display
  defp get_current_chunk(text, chunk_index, chunk_size) do
    chunks = chunk_text(text, chunk_size)
    Enum.at(chunks, chunk_index) || text
  end

  # Get image URL - generates presigned URL for S3 images
  defp get_image_url(url) do
    case TechShy.Storage.get(url) do
      {:ok, presigned_url} -> presigned_url
      {:error, _} -> url  # Fallback to original URL
    end
  end

  # Check if we're at the last chunk of the last message
  defp is_at_last_chunk(current_message, current_index, current_chunk, total_messages, chunk_size) do
    # At last message?
    if current_index >= total_messages - 1 do
      # If it's a text message, check if we're at the last chunk
      if current_message && current_message.type == :text do
        chunks = chunk_text(current_message.content, chunk_size)
        current_chunk >= length(chunks) - 1
      else
        # Image message, we're at the end
        true
      end
    else
      # Not at last message
      false
    end
  end
end
