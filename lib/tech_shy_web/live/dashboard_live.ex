defmodule TechShyWeb.DashboardLive do
  use TechShyWeb, :live_view

  alias TechShy.Devices
  alias TechShy.Messages
  alias TechShy.Storage

  @impl true
  def mount(_params, _session, socket) do
    # Get user from current_scope (the auth system uses scopes)
    user =
      case socket.assigns do
        %{current_scope: %{user: u}} -> u
        %{current_user: u} -> u
        _ -> nil
      end

    if user do
      devices = Devices.list_user_devices(user)
      selected_device = List.first(devices)

      # Subscribe to all user devices for status updates
      if connected?(socket) do
        Enum.each(devices, fn device ->
          Phoenix.PubSub.subscribe(TechShy.PubSub, "device:#{device.id}")
        end)
      end

      socket =
        socket
        |> assign(
          current_user: user,
          devices: devices,
          selected_device: selected_device,
          messages: [],
          messages_page: 1,
          messages_per_page: 10,
          has_more_messages: false,
          pairing_code: "",
          device_name: "",
          message_text: "",
          pairing_error: nil,
          send_error: nil,
          active_dashboard_tab: :messages,
          call_state: :idle,
          incoming_call: false
        )
        |> load_messages()
        |> allow_upload(:image,
          accept: ~w(.jpg .jpeg .png .gif .webp),
          max_entries: 1,
          max_file_size: 10_000_000
        )

      {:ok, socket}
    else
      {:ok, push_navigate(socket, to: ~p"/users/log-in")}
    end
  end

  @impl true
  def handle_event("pair_device", %{"pairing_code" => code, "device_name" => name, "language" => language}, socket) do
    case Devices.find_by_code(code) do
      nil ->
        {:noreply, assign(socket, pairing_error: "Invalid pairing code")}

      device ->
        # Set language first, then pair
        language_result = if language && language != "", do: Devices.update_language(device, language), else: {:ok, device}

        case language_result do
          {:ok, device_with_language} ->
            case Devices.pair_device(device_with_language, socket.assigns.current_user, name) do
              {:ok, paired_device} ->
                # Subscribe to the newly paired device
                Phoenix.PubSub.subscribe(TechShy.PubSub, "device:#{paired_device.id}")

                # Broadcast pairing event
                Phoenix.PubSub.broadcast(
                  TechShy.PubSub,
                  "device:#{paired_device.id}",
                  %{type: :paired}
                )

                devices = Devices.list_user_devices(socket.assigns.current_user)

                socket =
                  socket
                  |> assign(
                    devices: devices,
                    selected_device: paired_device,
                    pairing_code: "",
                    device_name: "",
                    pairing_error: nil
                  )
                  |> put_flash(:info, "Device paired successfully!")

                {:noreply, socket}

              {:error, :already_paired} ->
                {:noreply, assign(socket, pairing_error: "This device is already paired to another account")}

              {:error, _} ->
                {:noreply, assign(socket, pairing_error: "Failed to pair device")}
            end

          {:error, _} ->
            {:noreply, assign(socket, pairing_error: "Invalid language selection")}
        end
    end
  end

  @impl true
  def handle_event("update_device_language", params, socket) do
    device_id = String.to_integer(params["device_id"])
    device = Enum.find(socket.assigns.devices, &(&1.id == device_id))
    language = params["language"]

    case Devices.update_language(device, language) do
      {:ok, _updated_device} ->
        # Refresh devices list
        devices = Devices.list_user_devices(socket.assigns.current_user)

        socket =
          socket
          |> assign(devices: devices)
          |> put_flash(:info, "Device language updated successfully!")

        {:noreply, socket}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Failed to update device language")}
    end
  end

  @impl true
  def handle_event("select_device", params, socket) do
    # The parameter comes as "device-id" (with hyphen) from phx-value-device-id
    device_id_str = params["device-id"] || params["device_id"]
    device_id = String.to_integer(device_id_str)
    selected_device = Enum.find(socket.assigns.devices, &(&1.id == device_id))

    if selected_device do
      socket =
        socket
        |> assign(selected_device: selected_device, messages_page: 1)
        |> load_messages()

      {:noreply, socket}
    else
      {:noreply, put_flash(socket, :error, "Device not found")}
    end
  end

  @impl true
  def handle_event("load_more_messages", _params, socket) do
    socket =
      socket
      |> assign(messages_page: socket.assigns.messages_page + 1)
      |> load_messages()

    {:noreply, socket}
  end

  @impl true
  def handle_event("send_text", %{"message" => text}, socket) do
    if socket.assigns.selected_device && String.trim(text) != "" do
      case Messages.send_text(
             socket.assigns.current_user,
             socket.assigns.selected_device,
             text
           ) do
        {:ok, message} ->
          # Broadcast to device
          Phoenix.PubSub.broadcast(
            TechShy.PubSub,
            "device:#{socket.assigns.selected_device.id}",
            %{type: :new_message, message: message}
          )

          socket =
            socket
            |> assign(message_text: "", send_error: nil, messages_page: 1)
            |> load_messages()
            |> put_flash(:info, "Message sent!")

          {:noreply, socket}

        {:error, _} ->
          {:noreply, assign(socket, send_error: "Failed to send message")}
      end
    else
      {:noreply, assign(socket, send_error: "Please select a device and enter a message")}
    end
  end

  @impl true
  def handle_event("validate_upload", _params, socket) do
    {:noreply, socket}
  end

  @impl true
  def handle_event("delete_message", %{"id" => message_id}, socket) do
    message = Messages.get_message(message_id)

    case Messages.delete_message(message) do
      {:ok, deleted_message} ->
        # Update the message in the list
        updated_messages =
          Enum.map(socket.assigns.messages, fn msg ->
            if msg.id == deleted_message.id, do: deleted_message, else: msg
          end)

        # Broadcast to device to remove the message from view
        Phoenix.PubSub.broadcast(
          TechShy.PubSub,
          "device:#{socket.assigns.selected_device.id}",
          %{type: :message_deleted, message_id: deleted_message.id}
        )

        socket =
          socket
          |> assign(messages: updated_messages)
          |> put_flash(:info, "Message deleted successfully")

        {:noreply, socket}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Failed to delete message")}
    end
  end

  @impl true
  def handle_event("switch_dashboard_tab", %{"tab" => tab}, socket) do
    active_tab = String.to_existing_atom(tab)
    {:noreply, assign(socket, active_dashboard_tab: active_tab)}
  end

  @impl true
  def handle_event("restore_message", %{"id" => message_id}, socket) do
    message = Messages.get_message(message_id)

    case Messages.restore_message(message) do
      {:ok, restored_message} ->
        # Update the message in the list
        updated_messages =
          Enum.map(socket.assigns.messages, fn msg ->
            if msg.id == restored_message.id, do: restored_message, else: msg
          end)

        # Broadcast to device to show the message again
        Phoenix.PubSub.broadcast(
          TechShy.PubSub,
          "device:#{socket.assigns.selected_device.id}",
          %{type: :message_restored, message: restored_message}
        )

        socket =
          socket
          |> assign(messages: updated_messages)
          |> put_flash(:info, "Message restored successfully")

        {:noreply, socket}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Failed to restore message")}
    end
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
  def handle_event("end_video_call", _params, socket) do
    socket =
      socket
      |> assign(call_state: :idle)
      |> push_event("end_call", %{})

    {:noreply, socket}
  end

  @impl true
  def handle_event("call_error", %{"error" => error}, socket) do
    {:noreply, assign(socket, call_state: :idle) |> put_flash(:error, "Call error: #{error}")}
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
  def handle_event("send_image", _params, socket) do
    if socket.assigns.selected_device do
      uploaded_files =
        consume_uploaded_entries(socket, :image, fn %{path: path}, entry ->
          # Upload to storage - pass content type to ensure proper extension
          ext = Path.extname(entry.client_name)
          
          case Storage.put(path, content_type: entry.client_type, filename: generate_upload_filename(ext)) do
            {:ok, url} -> {:ok, url}
            {:error, _} -> {:postpone, :error}
          end
        end)

      case uploaded_files do
        [url] ->
          case Messages.send_image(
                 socket.assigns.current_user,
                 socket.assigns.selected_device,
                 url
               ) do
            {:ok, message} ->
              # Broadcast to device
              Phoenix.PubSub.broadcast(
                TechShy.PubSub,
                "device:#{socket.assigns.selected_device.id}",
                %{type: :new_message, message: message}
              )

              socket =
                socket
                |> assign(send_error: nil, messages_page: 1)
                |> load_messages()
                |> put_flash(:info, "Image sent!")

              {:noreply, socket}

            {:error, _} ->
              {:noreply, assign(socket, send_error: "Failed to send image")}
          end

        [] ->
          {:noreply, assign(socket, send_error: "Please select an image")}

        _ ->
          {:noreply, assign(socket, send_error: "Upload failed")}
      end
    else
      {:noreply, assign(socket, send_error: "Please select a device first")}
    end
  end

  @impl true
  def handle_info(%{type: :message_status_updated, message: updated_message}, socket) do
    # Update the message in the list if it's in the current page
    updated_messages =
      Enum.map(socket.assigns.messages, fn msg ->
        if msg.id == updated_message.id, do: updated_message, else: msg
      end)

    {:noreply, assign(socket, messages: updated_messages)}
  end

  @impl true
  def handle_info(%{type: :device_last_seen_updated, device: updated_device}, socket) do
    # Update the device in the list
    updated_devices =
      Enum.map(socket.assigns.devices, fn dev ->
        if dev.id == updated_device.id, do: updated_device, else: dev
      end)

    # Also update selected_device if it's the one that was updated
    selected_device =
      if socket.assigns.selected_device && socket.assigns.selected_device.id == updated_device.id do
        updated_device
      else
        socket.assigns.selected_device
      end

    {:noreply, assign(socket, devices: updated_devices, selected_device: selected_device)}
  end

  @impl true
  def handle_info({:incoming_call, _payload}, socket) do
    # Admin can receive incoming calls from tablet
    # Automatically switch to video call tab so user sees the incoming call
    {:noreply, assign(socket, incoming_call: true, active_dashboard_tab: :video_call)}
  end

  @impl true
  def handle_info({:call_accepted, _payload}, socket) do
    {:noreply, assign(socket, call_state: :connected)}
  end

  @impl true
  def handle_info({:call_rejected, _payload}, socket) do
    {:noreply, assign(socket, call_state: :idle, incoming_call: false) |> put_flash(:error, "Call was rejected")}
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
    {:noreply, assign(socket, call_state: :idle) |> put_flash(:info, "Call disconnected")}
  end

  @impl true
  def handle_info({:call_error, %{error: error}}, socket) do
    {:noreply, assign(socket, call_state: :idle) |> put_flash(:error, "Call error: #{error}")}
  end

  @impl true
  def handle_info(_msg, socket) do
    # Ignore other PubSub messages (like :paired, :new_message from other devices)
    {:noreply, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="min-h-screen bg-gray-50">
      <!-- Header -->
      <div class="bg-blue-600 text-white p-6 shadow-lg">
        <div class="max-w-7xl mx-auto flex justify-between items-center">
          <h1 class="text-3xl font-bold">Admin Dashboard</h1>
          <div class="flex items-center gap-4">
            <span class="text-lg"><%= @current_user.email %></span>
            <.link
              navigate={~p"/users/settings"}
              class="bg-blue-700 hover:bg-blue-800 px-4 py-2 rounded-lg transition-colors"
            >
              Settings
            </.link>
            <.link
              href={~p"/users/log-out"}
              method="delete"
              class="bg-blue-700 hover:bg-blue-800 px-4 py-2 rounded-lg transition-colors"
            >
              Log Out
            </.link>
          </div>
        </div>
      </div>

      <div class="max-w-7xl mx-auto p-8">
        <div class="grid grid-cols-1 lg:grid-cols-2 gap-8">
          <!-- Pair New Device -->
          <div class="bg-white rounded-lg shadow-lg p-6">
            <h2 class="text-2xl font-bold text-gray-800 mb-6">Pair New Device</h2>

            <form phx-submit="pair_device" class="space-y-4">
              <div>
                <label class="block text-sm font-medium text-gray-700 mb-2">
                  Pairing Code (from tablet)
                </label>
                <input
                  type="text"
                  name="pairing_code"
                  value={@pairing_code}
                  placeholder="123456"
                  maxlength="6"
                  pattern="[0-9]{6}"
                  class="w-full px-4 py-3 text-2xl font-mono text-gray-900 placeholder-gray-400 border border-gray-300 rounded-lg focus:ring-2 focus:ring-blue-500 focus:border-blue-500 bg-white"
                  required
                />
              </div>

              <div>
                <label class="block text-sm font-medium text-gray-700 mb-2">
                  Device Name (optional)
                </label>
                <input
                  type="text"
                  name="device_name"
                  value={@device_name}
                  placeholder="Mom's Tablet"
                  class="w-full px-4 py-3 text-gray-900 placeholder-gray-400 border border-gray-300 rounded-lg focus:ring-2 focus:ring-blue-500 focus:border-blue-500 bg-white"
                />
              </div>

              <div>
                <label class="block text-sm font-medium text-gray-700 mb-2">
                  Device Language
                </label>
                <select
                  name="language"
                  class="w-full px-4 py-3 text-gray-900 border border-gray-300 rounded-lg focus:ring-2 focus:ring-blue-500 focus:border-blue-500 bg-white"
                >
                  <option value="en">English</option>
                  <option value="ro">Romanian (Română)</option>
                </select>
              </div>

              <%= if @pairing_error do %>
                <div class="bg-red-50 border border-red-200 text-red-700 px-4 py-3 rounded-lg">
                  <%= @pairing_error %>
                </div>
              <% end %>

              <button
                type="submit"
                class="w-full bg-blue-600 hover:bg-blue-700 text-white font-bold py-3 px-6 rounded-lg transition-colors"
              >
                Pair Device
              </button>
            </form>
          </div>

          <!-- Paired Devices List -->
          <div class="bg-white rounded-lg shadow-lg p-6">
            <h2 class="text-2xl font-bold text-gray-800 mb-6">Your Devices</h2>

            <%= if @devices == [] do %>
              <p class="text-gray-500 text-center py-8">
                No devices paired yet. Pair a device using the form on the left.
              </p>
            <% else %>
              <div class="space-y-3">
                <%= for device <- @devices do %>
                  <div
                    class={[
                      "w-full px-4 py-3 rounded-lg border-2 transition-colors",
                      if(@selected_device && @selected_device.id == device.id,
                        do: "border-blue-600 bg-blue-50",
                        else: "border-gray-200"
                      )
                    ]}
                  >
                    <button
                      phx-click="select_device"
                      phx-value-device-id={device.id}
                      class="w-full text-left"
                    >
                      <div class="font-semibold text-lg text-gray-900">
                        <%= device.name || "Unnamed Device" %>
                      </div>
                      <div class="text-sm text-gray-600">
                        Paired <%= format_date_bucharest(device.paired_at, "%B %d, %Y") %>
                      </div>
                      <%= if device.last_seen_at do %>
                        <div class="text-xs text-gray-500 mt-1">
                          Last seen <%= format_relative_time(device.last_seen_at) %>
                        </div>
                      <% end %>
                    </button>

                    <div class="mt-2 pt-2 border-t border-gray-200">
                      <label class="block text-xs font-medium text-gray-600 mb-1">
                        Language
                      </label>
                      <form phx-change="update_device_language">
                        <input type="hidden" name="device_id" value={device.id} />
                        <select
                          name="language"
                          class="w-full px-2 py-1 text-sm text-gray-900 border border-gray-300 rounded focus:ring-2 focus:ring-blue-500 focus:border-blue-500 bg-white"
                        >
                          <option value="en" selected={device.language == "en"}>English</option>
                          <option value="ro" selected={device.language == "ro"}>
                            Romanian (Română)
                          </option>
                        </select>
                      </form>
                    </div>
                  </div>
                <% end %>
              </div>
            <% end %>
          </div>
        </div>

        <!-- Tab Navigation (only show if device is selected) -->
        <%= if @selected_device do %>
          <div class="mt-8 bg-white rounded-lg shadow-lg overflow-hidden">
            <!-- Tab Headers -->
            <div class="flex border-b border-gray-200">
              <button
                phx-click="switch_dashboard_tab"
                phx-value-tab="messages"
                class={[
                  "flex-1 py-4 px-6 text-lg font-semibold transition-colors",
                  if(@active_dashboard_tab == :messages,
                    do: "bg-blue-600 text-white border-b-4 border-blue-800",
                    else: "bg-gray-50 text-gray-700 hover:bg-gray-100"
                  )
                ]}
              >
                Messages
              </button>
              <button
                phx-click="switch_dashboard_tab"
                phx-value-tab="video_call"
                class={[
                  "flex-1 py-4 px-6 text-lg font-semibold transition-colors",
                  if(@active_dashboard_tab == :video_call,
                    do: "bg-blue-600 text-white border-b-4 border-blue-800",
                    else: "bg-gray-50 text-gray-700 hover:bg-gray-100"
                  )
                ]}
              >
                Video Call
              </button>
            </div>

            <!-- Tab Content -->
            <div class="p-6">
              <%= if @active_dashboard_tab == :messages do %>
                <!-- Messages Tab Content -->
                <div>
                  <h2 class="text-2xl font-bold text-gray-800 mb-6">
                    Send Message to <%= @selected_device.name || "Unnamed Device" %>
                  </h2>

                  <%= if @send_error do %>
                    <div class="bg-red-50 border border-red-200 text-red-700 px-4 py-3 rounded-lg mb-4">
                      <%= @send_error %>
                    </div>
                  <% end %>

                  <div class="grid grid-cols-1 lg:grid-cols-2 gap-6">
                    <!-- Text Message -->
                    <div>
                      <h3 class="text-lg font-semibold text-gray-700 mb-4">Send Text Message</h3>
                      <form phx-submit="send_text" class="space-y-4" id="text-message-form">
                        <textarea
                          name="message"
                          value={@message_text}
                          placeholder="Enter your message... (Ctrl+Enter to send)"
                          rows="5"
                          phx-hook="SubmitOnCtrlEnter"
                          id="message-textarea"
                          class="w-full px-4 py-3 text-gray-900 placeholder-gray-400 border border-gray-300 rounded-lg focus:ring-2 focus:ring-blue-500 focus:border-blue-500 bg-white text-lg"
                          required
                        ></textarea>
                        <button
                          type="submit"
                          class="w-full bg-green-600 hover:bg-green-700 text-white font-bold py-3 px-6 rounded-lg transition-colors"
                        >
                          Send Text
                        </button>
                      </form>
                    </div>

                    <!-- Image Upload -->
                    <div>
                      <h3 class="text-lg font-semibold text-gray-700 mb-4">Send Image</h3>
                      <form phx-submit="send_image" phx-change="validate_upload" class="space-y-4">
                        <div
                          phx-hook="DragDrop"
                          id="image-drop-zone"
                          class="border-2 border-dashed border-gray-300 rounded-lg p-6 text-center cursor-pointer hover:border-blue-400 transition-colors"
                          phx-click={JS.dispatch("click", to: "##{@uploads.image.ref}")}
                        >
                          <.live_file_input upload={@uploads.image} class="hidden" />
                          <div class="flex flex-col items-center gap-2 pointer-events-none">
                            <svg
                              class="w-12 h-12 text-gray-400"
                              fill="none"
                              stroke="currentColor"
                              viewBox="0 0 24 24"
                            >
                              <path
                                stroke-linecap="round"
                                stroke-linejoin="round"
                                stroke-width="2"
                                d="M4 16l4.586-4.586a2 2 0 012.828 0L16 16m-2-2l1.586-1.586a2 2 0 012.828 0L20 14m-6-6h.01M6 20h12a2 2 0 002-2V6a2 2 0 00-2-2H6a2 2 0 00-2 2v12a2 2 0 002 2z"
                              />
                            </svg>
                            <span class="text-gray-600">Click or drag image here</span>
                            <span class="text-sm text-gray-500">(JPG, PNG, GIF, WEBP - max 10MB)</span>
                          </div>

                          <%= for entry <- @uploads.image.entries do %>
                            <div class="mt-4">
                              <div class="text-sm text-gray-700"><%= entry.client_name %></div>
                              <div class="w-full bg-gray-200 rounded-full h-2 mt-2">
                                <div
                                  class="bg-blue-600 h-2 rounded-full"
                                  style={"width: #{entry.progress}%"}
                                >
                                </div>
                              </div>
                            </div>
                          <% end %>
                        </div>

                        <button
                          type="submit"
                          disabled={@uploads.image.entries == []}
                          class="w-full bg-green-600 hover:bg-green-700 disabled:bg-gray-300 disabled:cursor-not-allowed text-white font-bold py-3 px-6 rounded-lg transition-colors"
                        >
                          Send Image
                        </button>
                      </form>
                    </div>
                  </div>

                  <!-- Message History -->
                  <%= if @messages != [] do %>
                    <div class="mt-8">
                      <h2 class="text-2xl font-bold text-gray-800 mb-6">
                        Message History
                      </h2>

                      <div class="space-y-4">
                        <%= for message <- @messages do %>
                          <div class={[
                            "border rounded-lg p-4 transition-colors",
                            if(message.deleted_at,
                              do: "border-red-300 bg-red-50 opacity-60",
                              else: "border-gray-200 hover:bg-gray-50"
                            )
                          ]}>
                            <div class="flex justify-between items-start mb-2">
                              <div class="flex items-center gap-2">
                                <span class={[
                                  "px-3 py-1 rounded-full text-sm font-medium",
                                  if(message.type == :text,
                                    do: "bg-blue-100 text-blue-800",
                                    else: "bg-purple-100 text-purple-800"
                                  )
                                ]}>
                                  <%= if message.type == :text, do: "Text", else: "Image" %>
                                </span>
                                <%= if message.deleted_at do %>
                                  <span class="px-2 py-1 rounded text-xs bg-red-100 text-red-700 font-medium">
                                    Deleted
                                  </span>
                                <% end %>
                              </div>
                              <div class="flex items-center gap-2">
                                <span class={[
                                  "px-2 py-1 rounded text-xs",
                                  case message.status do
                                    :sent -> "bg-gray-100 text-gray-700"
                                    :delivered -> "bg-yellow-100 text-yellow-700"
                                    :displayed -> "bg-green-100 text-green-700"
                                  end
                                ]}>
                                  <%= String.capitalize(to_string(message.status)) %>
                                </span>
                                <span class="text-sm text-gray-500">
                                  <%= format_date_bucharest(message.inserted_at, "%b %d, %I:%M %p") %>
                                </span>
                              </div>
                            </div>

                            <%= if message.type == :text do %>
                              <p class="text-gray-900 mt-2"><%= message.content %></p>
                            <% else %>
                              <div class="mt-2">
                                <img
                                  src={get_image_url(message.content)}
                                  alt="Message image"
                                  class="max-w-xs rounded-lg border border-gray-200"
                                />
                              </div>
                            <% end %>

                            <div class="mt-3 pt-3 border-t border-gray-200 flex gap-2">
                              <%= if message.deleted_at do %>
                                <button
                                  phx-click="restore_message"
                                  phx-value-id={message.id}
                                  class="text-sm bg-green-600 hover:bg-green-700 text-white font-medium py-1 px-3 rounded transition-colors"
                                >
                                  Restore
                                </button>
                              <% else %>
                                <button
                                  phx-click="delete_message"
                                  phx-value-id={message.id}
                                  class="text-sm bg-red-600 hover:bg-red-700 text-white font-medium py-1 px-3 rounded transition-colors"
                                >
                                  Delete
                                </button>
                              <% end %>
                            </div>
                          </div>
                        <% end %>

                        <%= if @has_more_messages do %>
                          <div class="text-center pt-4">
                            <button
                              phx-click="load_more_messages"
                              class="bg-gray-200 hover:bg-gray-300 text-gray-700 font-semibold py-2 px-6 rounded-lg transition-colors"
                            >
                              Load More Messages
                            </button>
                          </div>
                        <% end %>
                      </div>
                    </div>
                  <% end %>
                </div>
              <% else %>
                <!-- Video Call Tab Content -->
                <div
                  phx-hook="VideoCall"
                  id="video-call-container"
                  data-device-id={@selected_device.id}
                  data-user-id={@current_user.id}
                  data-is-admin="true"
                >
                  <%= if @incoming_call && @call_state == :idle do %>
                    <!-- Incoming Call Overlay -->
                    <div class="fixed inset-0 bg-black bg-opacity-90 z-50 flex items-center justify-center">
                      <div class="bg-white rounded-3xl shadow-2xl p-12 max-w-2xl w-full text-center">
                        <div class="text-blue-600 mb-8">
                          <svg
                            class="w-32 h-32 mx-auto mb-6 animate-pulse"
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
                        <h3 class="text-5xl font-bold text-gray-800 mb-4">Incoming Call</h3>
                        <p class="text-2xl text-gray-600 mb-12">
                          <%= @selected_device.name || "Device" %> is calling you
                        </p>

                        <div class="flex gap-8 justify-center">
                          <button
                            phx-click="reject_call"
                            class="bg-red-600 hover:bg-red-700 text-white font-bold text-2xl py-6 px-12 rounded-2xl transition-colors shadow-xl"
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
                              <span>Reject</span>
                            </div>
                          </button>

                          <button
                            phx-click="accept_call"
                            class="bg-green-600 hover:bg-green-700 text-white font-bold text-2xl py-6 px-12 rounded-2xl transition-colors shadow-xl"
                          >
                            <div class="flex items-center gap-4">
                              <svg class="w-10 h-10" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                                <path
                                  stroke-linecap="round"
                                  stroke-linejoin="round"
                                  stroke-width="2"
                                  d="M5 13l4 4L19 7"
                                />
                              </svg>
                              <span>Accept</span>
                            </div>
                          </button>
                        </div>
                      </div>
                    </div>
                  <% end %>

                  <%= if @call_state == :idle && !@incoming_call do %>
                    <!-- Idle State - Show Call Button -->
                    <div class="text-center py-12">
                      <div class="text-gray-400 mb-8">
                        <svg
                          class="w-32 h-32 mx-auto mb-6"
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
                      <h3 class="text-4xl font-bold text-gray-700 mb-4">Video Call</h3>
                      <p class="text-2xl text-gray-600 mb-8">
                        Call <%= @selected_device.name || "the device" %>
                      </p>
                      <button
                        phx-click="start_video_call"
                        class="bg-green-600 hover:bg-green-700 text-white font-bold text-2xl py-6 px-12 rounded-xl transition-colors shadow-lg"
                      >
                        <div class="flex items-center gap-4">
                          <svg class="w-8 h-8" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                            <path
                              stroke-linecap="round"
                              stroke-linejoin="round"
                              stroke-width="2"
                              d="M15 10l4.553-2.276A1 1 0 0121 8.618v6.764a1 1 0 01-1.447.894L15 14M5 18h8a2 2 0 002-2V8a2 2 0 00-2-2H5a2 2 0 00-2 2v8a2 2 0 002 2z"
                            />
                          </svg>
                          <span>Start Video Call</span>
                        </div>
                      </button>
                    </div>
                  <% else %>
                    <!-- Calling/Connected State - Show Video -->
                    <div class="relative bg-black rounded-lg overflow-hidden" style="aspect-ratio: 16/9;">
                      <!-- Remote Video (Full Screen) -->
                      <video
                        id="remote-video"
                        autoplay
                        playsinline
                        class="w-full h-full object-cover"
                      ></video>

                      <!-- Local Video (Picture-in-Picture) -->
                      <div class="absolute top-4 right-4 w-64 h-48 bg-gray-800 rounded-lg overflow-hidden shadow-2xl border-2 border-white">
                        <video
                          id="local-video"
                          autoplay
                          playsinline
                          muted
                          class="w-full h-full object-cover"
                        ></video>
                      </div>

                      <!-- Call Status Indicator -->
                      <div class="absolute top-4 left-4 bg-black bg-opacity-70 text-white px-4 py-2 rounded-lg">
                        <%= case @call_state do %>
                          <% :calling -> %>
                            <div class="flex items-center gap-2">
                              <div class="w-3 h-3 bg-yellow-500 rounded-full animate-pulse"></div>
                              <span class="text-lg">Calling...</span>
                            </div>
                          <% :connected -> %>
                            <div class="flex items-center gap-2">
                              <div class="w-3 h-3 bg-green-500 rounded-full"></div>
                              <span class="text-lg">Connected</span>
                            </div>
                          <% _ -> %>
                            <span class="text-lg">Idle</span>
                        <% end %>
                      </div>

                      <!-- Call Controls -->
                      <div class="absolute bottom-4 left-1/2 transform -translate-x-1/2 flex gap-4">
                        <button
                          phx-click="end_video_call"
                          class="bg-red-600 hover:bg-red-700 text-white font-bold py-4 px-8 rounded-full transition-colors shadow-lg"
                        >
                          <div class="flex items-center gap-2">
                            <svg class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                              <path
                                stroke-linecap="round"
                                stroke-linejoin="round"
                                stroke-width="2"
                                d="M6 18L18 6M6 6l12 12"
                              />
                            </svg>
                            <span class="text-xl">End Call</span>
                          </div>
                        </button>
                      </div>
                    </div>
                  <% end %>
                </div>
              <% end %>
            </div>
          </div>
        <% end %>
      </div>
    </div>
    """
  end

  defp load_messages(socket) do
    if socket.assigns.selected_device do
      %{messages: new_messages, has_more: has_more} =
        Messages.list_device_messages_paginated(
          socket.assigns.selected_device,
          page: socket.assigns.messages_page,
          per_page: socket.assigns.messages_per_page
        )

      # Append to existing messages for "load more" functionality
      messages =
        if socket.assigns.messages_page == 1 do
          new_messages
        else
          socket.assigns.messages ++ new_messages
        end

      assign(socket, messages: messages, has_more_messages: has_more)
    else
      assign(socket, messages: [], has_more_messages: false)
    end
  end

  defp generate_upload_filename(ext) do
    timestamp = System.system_time(:millisecond)
    random = :crypto.strong_rand_bytes(8) |> Base.url_encode64(padding: false)
    "uploads/#{timestamp}-#{random}#{ext}"
  end

  # Get image URL - generates presigned URL for S3 images
  defp get_image_url(url) do
    case TechShy.Storage.get(url) do
      {:ok, presigned_url} -> presigned_url
      {:error, _} -> url  # Fallback to original URL
    end
  end

  defp to_bucharest_time(datetime) do
    # Convert UTC to Bucharest time (UTC+3 for EEST, UTC+2 for EET)
    DateTime.add(datetime, 3, :hour)
  end

  defp format_date_bucharest(datetime, format) do
    datetime
    |> to_bucharest_time()
    |> Calendar.strftime(format)
  end

  defp format_relative_time(datetime) do
    now = DateTime.utc_now()
    diff_seconds = DateTime.diff(now, datetime, :second)

    cond do
      diff_seconds < 60 ->
        "just now"

      diff_seconds < 3600 ->
        minutes = div(diff_seconds, 60)
        "#{minutes} #{if minutes == 1, do: "minute", else: "minutes"} ago"

      diff_seconds < 86400 ->
        hours = div(diff_seconds, 3600)
        "#{hours} #{if hours == 1, do: "hour", else: "hours"} ago"

      diff_seconds < 604_800 ->
        days = div(diff_seconds, 86400)
        "#{days} #{if days == 1, do: "day", else: "days"} ago"

      true ->
        format_date_bucharest(datetime, "%B %d, %Y at %I:%M %p")
    end
  end
end
