// If you want to use Phoenix channels, run `mix help phx.gen.channel`
// to get started and then uncomment the line below.
// import "./user_socket.js"

// You can include dependencies in two ways.
//
// The simplest option is to put them in assets/vendor and
// import them using relative paths:
//
//     import "../vendor/some-package.js"
//
// Alternatively, you can `npm install some-package --prefix assets` and import
// them using a path starting with the package name:
//
//     import "some-package"
//
// If you have dependencies that try to import CSS, esbuild will generate a separate `app.css` file.
// To load it, simply add a second `<link>` to your `root.html.heex` file.

// Include phoenix_html to handle method=PUT/DELETE in forms and buttons.
import "phoenix_html"
// Establish Phoenix Socket and LiveView configuration.
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import {hooks as colocatedHooks} from "phoenix-colocated/tech_shy"
import topbar from "../vendor/topbar"

// Custom hooks
const Hooks = {}

Hooks.SubmitOnCtrlEnter = {
  mounted() {
    this.handleKeyDown = (e) => {
      if ((e.ctrlKey || e.metaKey) && e.key === "Enter") {
        e.preventDefault()
        e.stopPropagation()
        // Submit the form
        const form = this.el.closest("form")
        if (form) {
          form.requestSubmit()
        }
      }
    }
    this.el.addEventListener("keydown", this.handleKeyDown)
  },
  destroyed() {
    this.el.removeEventListener("keydown", this.handleKeyDown)
  }
}

// Wake Lock Hook - keeps screen on for tablet devices
Hooks.WakeLock = {
  mounted() {
    this.wakeLock = null

    // Request wake lock
    this.requestWakeLock = async () => {
      try {
        if ("wakeLock" in navigator) {
          this.wakeLock = await navigator.wakeLock.request("screen")
          console.log("Wake Lock is active")

          // Listen for release event
          this.wakeLock.addEventListener("release", () => {
            console.log("Wake Lock was released")
          })
        } else {
          console.warn("Wake Lock API not supported")
        }
      } catch (err) {
        console.error(`${err.name}, ${err.message}`)
      }
    }

    // Re-acquire wake lock when page becomes visible
    this.handleVisibilityChange = () => {
      if (this.wakeLock !== null && document.visibilityState === "visible") {
        this.requestWakeLock()
      }
    }

    // Initial wake lock request
    this.requestWakeLock()

    // Re-acquire on visibility change
    document.addEventListener("visibilitychange", this.handleVisibilityChange)
  },

  destroyed() {
    // Release wake lock when component is destroyed
    if (this.wakeLock !== null) {
      this.wakeLock.release()
        .then(() => {
          this.wakeLock = null
          console.log("Wake Lock released on destroy")
        })
    }

    document.removeEventListener("visibilitychange", this.handleVisibilityChange)
  }
}

// Cache Image Hook - caches images locally in browser using Cache API
Hooks.CacheImage = {
  mounted() {
    const imageUrl = this.el.dataset.url
    const img = this.el

    if (!imageUrl) return

    // Add loading spinner
    this.showLoading()

    // Check if Cache API is supported
    if (!('caches' in window)) {
      console.log('[CacheImage] Cache API not supported, using direct load')
      // Fallback to normal image loading
      img.src = imageUrl
      img.onload = () => this.hideLoading()
      img.onerror = () => this.hideLoading()
      return
    }

    const cacheName = 'tech-shy-images-v1'

    caches.open(cacheName).then(cache => {
      cache.match(imageUrl).then(response => {
        if (response) {
          // ✅ Found in cache - load instantly from cache (NO SERVER REQUEST)
          console.log('[CacheImage] ✅ Loading from cache (NO server request):', imageUrl)
          response.blob().then(blob => {
            const objectUrl = URL.createObjectURL(blob)
            img.src = objectUrl
            img.onload = () => this.hideLoading()
          })
        } else {
          // ⬇️ Not in cache - fetch from server and store in cache
          console.log('[CacheImage] ⬇️ Fetching from server (not in cache):', imageUrl)
          // Use fetch with cache mode to ensure we store the response
          fetch(imageUrl, {
            cache: 'force-cache'  // Use browser cache if available, otherwise fetch
          })
            .then(res => {
              if (res.ok) {
                // Store a clone in cache
                cache.put(imageUrl, res.clone())
                console.log('[CacheImage] 💾 Stored in cache:', imageUrl)

                // Use the response for display
                return res.blob()
              } else {
                throw new Error('Failed to fetch image')
              }
            })
            .then(blob => {
              const objectUrl = URL.createObjectURL(blob)
              img.src = objectUrl
              img.onload = () => this.hideLoading()
            })
            .catch(err => {
              console.error('[CacheImage] ❌ Failed to load or cache image:', err)
              // Fallback to direct URL
              img.src = imageUrl
              img.onload = () => this.hideLoading()
              img.onerror = () => this.hideLoading()
            })
        }
      })
    }).catch(err => {
      console.error('[CacheImage] ❌ Cache API error:', err)
      // Fallback to normal image loading
      img.src = imageUrl
      img.onload = () => this.hideLoading()
      img.onerror = () => this.hideLoading()
    })

    // Listen for cache deletion events from server
    this.handleEvent("clear_image_cache", ({ url }) => {
      if (!('caches' in window)) return

      const cacheName = 'tech-shy-images-v1'
      caches.open(cacheName).then(cache => {
        cache.delete(url).then(deleted => {
          if (deleted) {
            console.log('[CacheImage] 🗑️ Deleted from cache:', url)
          }
        })
      })
    })
  },

  destroyed() {
    // Clean up if needed
    if (this.el.src && this.el.src.startsWith('blob:')) {
      URL.revokeObjectURL(this.el.src)
    }
    this.hideLoading()
  },

  showLoading() {
    // Create loading spinner overlay
    const spinner = document.createElement('div')
    spinner.className = 'image-loading-spinner'
    spinner.innerHTML = `
      <svg class="animate-spin h-16 w-16 text-blue-500" xmlns="http://www.w3.org/2000/svg" fill="none" viewBox="0 0 24 24">
        <circle class="opacity-25" cx="12" cy="12" r="10" stroke="currentColor" stroke-width="4"></circle>
        <path class="opacity-75" fill="currentColor" d="M4 12a8 8 0 018-8V0C5.373 0 0 5.373 0 12h4zm2 5.291A7.962 7.962 0 014 12H0c0 3.042 1.135 5.824 3 7.938l3-2.647z"></path>
      </svg>
    `
    
    // Position spinner over the image
    const parent = this.el.parentElement
    parent.style.position = 'relative'
    spinner.style.position = 'absolute'
    spinner.style.top = '0'
    spinner.style.left = '0'
    spinner.style.right = '0'
    spinner.style.bottom = '0'
    spinner.style.display = 'flex'
    spinner.style.alignItems = 'center'
    spinner.style.justifyContent = 'center'
    spinner.style.backgroundColor = 'rgba(255, 255, 255, 0.9)'
    spinner.style.zIndex = '10'
    
    parent.appendChild(spinner)
    this.spinner = spinner
  },

  hideLoading() {
    if (this.spinner && this.spinner.parentElement) {
      this.spinner.parentElement.removeChild(this.spinner)
      this.spinner = null
    }
  }
}

// Global function to clear image from cache (can be called from LiveView)
window.clearImageCache = function(imageUrl) {
  if (!('caches' in window)) {
    console.log('[CacheImage] Cache API not supported')
    return Promise.resolve()
  }

  const cacheName = 'tech-shy-images-v1'
  return caches.open(cacheName).then(cache => {
    return cache.delete(imageUrl).then(deleted => {
      if (deleted) {
        console.log('[CacheImage] 🗑️ Deleted from cache:', imageUrl)
      } else {
        console.log('[CacheImage] ℹ️ Not found in cache (already cleared):', imageUrl)
      }
      return deleted
    })
  }).catch(err => {
    console.error('[CacheImage] ❌ Error deleting from cache:', err)
    return false
  })
}

// Cache Manager Hook - listens for cache management events from server
Hooks.CacheManager = {
  mounted() {
    // Listen for cache clear events
    this.handleEvent("clear_image_cache", ({ url }) => {
      window.clearImageCache(url)
    })
  }
}

// Drag and Drop Hook - enables file drag and drop on upload areas
Hooks.DragDrop = {
  mounted() {
    // Get the file input element
    const fileInput = this.el.querySelector('input[type="file"]')

    if (!fileInput) return

    // Prevent default drag behaviors on the drop zone
    ;['dragenter', 'dragover', 'dragleave', 'drop'].forEach(eventName => {
      this.el.addEventListener(eventName, (e) => {
        e.preventDefault()
        e.stopPropagation()
      }, false)
    })

    // Add visual feedback for drag over
    this.el.addEventListener('dragenter', () => {
      this.el.classList.add('border-blue-500', 'bg-blue-50')
    })

    this.el.addEventListener('dragleave', (e) => {
      // Only remove styling if we're leaving the drop zone entirely
      if (e.target === this.el) {
        this.el.classList.remove('border-blue-500', 'bg-blue-50')
      }
    })

    this.el.addEventListener('drop', (e) => {
      this.el.classList.remove('border-blue-500', 'bg-blue-50')

      // Get the dropped files
      const files = e.dataTransfer.files

      if (files.length > 0) {
        // Set the files to the input element
        // Create a new DataTransfer to set files on the input
        const dataTransfer = new DataTransfer()
        Array.from(files).forEach(file => dataTransfer.items.add(file))
        fileInput.files = dataTransfer.files

        // Trigger change event so LiveView processes the upload
        fileInput.dispatchEvent(new Event('change', { bubbles: true }))
      }
    })
  }
}

// Dynamic Text Chunking Hook - calculates optimal chunk size based on display area
Hooks.DynamicChunking = {
  mounted() {
    this.calculateChunkSize = () => {
      // Find the text display area
      const displayArea = this.el.querySelector('.text-display-area')
      if (!displayArea) return

      // Get the computed styles
      const computedStyle = window.getComputedStyle(displayArea)
      const fontSize = parseFloat(computedStyle.fontSize)
      const lineHeight = parseFloat(computedStyle.lineHeight) || fontSize * 1.5

      // Get available dimensions (accounting for padding)
      const paddingTop = parseFloat(computedStyle.paddingTop) || 0
      const paddingBottom = parseFloat(computedStyle.paddingBottom) || 0
      const paddingLeft = parseFloat(computedStyle.paddingLeft) || 0
      const paddingRight = parseFloat(computedStyle.paddingRight) || 0

      const availableHeight = displayArea.clientHeight - paddingTop - paddingBottom
      const availableWidth = displayArea.clientWidth - paddingLeft - paddingRight

      // Calculate how many lines can fit
      const linesPerScreen = Math.floor(availableHeight / lineHeight)

      // Estimate characters per line (rough average, accounting for variable width)
      // Using a conservative estimate: 0.6 * fontSize as average char width
      const avgCharWidth = fontSize * 0.6
      const charsPerLine = Math.floor(availableWidth / avgCharWidth)

      // Total characters that can fit on screen
      const chunkSize = Math.max(100, linesPerScreen * charsPerLine)

      console.log('Calculated chunk size:', chunkSize, {
        availableHeight,
        availableWidth,
        fontSize,
        lineHeight,
        linesPerScreen,
        charsPerLine
      })

      // Push the chunk size to the LiveView
      this.pushEvent("update_chunk_size", { chunk_size: chunkSize })
    }

    // Calculate initial chunk size
    setTimeout(() => this.calculateChunkSize(), 100)

    // Recalculate on window resize
    this.handleResize = () => {
      this.calculateChunkSize()
    }
    window.addEventListener('resize', this.handleResize)

    // Recalculate on orientation change (for tablets)
    this.handleOrientationChange = () => {
      setTimeout(() => this.calculateChunkSize(), 200)
    }
    window.addEventListener('orientationchange', this.handleOrientationChange)
  },

  destroyed() {
    window.removeEventListener('resize', this.handleResize)
    window.removeEventListener('orientationchange', this.handleOrientationChange)
  }
}

// WebRTC Video Call Hook - handles peer-to-peer video calling
Hooks.VideoCall = {
  mounted() {
    this.peerConnection = null
    this.channel = null
    this.socket = null  // Track socket for cleanup
    this.localStream = null
    this.remoteStream = null
    this.pendingOffer = null  // Store offer until user accepts call
    this.pendingIceCandidates = []  // Store ICE candidates until peer connection is ready
    this.audioContext = null  // For mobile audio unlock
    this.userAcceptedCall = false  // Track if user clicked Accept (for mobile audio)
    this.deviceId = this.el.dataset.deviceId
    this.isAdmin = this.el.dataset.isAdmin === "true"

    // Get user/device info for socket connection
    const currentUserId = this.el.dataset.userId
    const deviceUuid = this.el.dataset.deviceUuid

    // Connect to Phoenix Socket
    const socketParams = currentUserId
      ? { current_user_id: currentUserId }
      : { device_uuid: deviceUuid }

    this.socket = new Socket("/socket", { params: socketParams })
    this.socket.connect()

    // Join the video call channel for this device
    this.channel = this.socket.channel(`video_call:${this.deviceId}`, {})

    this.channel.join()
      .receive("ok", () => {
        console.log("[VideoCall] Joined channel successfully")
      })
      .receive("error", (resp) => {
        console.error("[VideoCall] Unable to join channel", resp)
      })

    // Setup channel listeners
    this.setupChannelListeners()

    // Listen for events from LiveView
    this.handleEvent("start_call", () => {
      console.log("[VideoCall] Starting call")
      this.startCall()
    })

    this.handleEvent("accept_call", () => {
      console.log("[VideoCall] Accepting call")
      this.acceptCall()
    })

    this.handleEvent("reject_call", () => {
      console.log("[VideoCall] Rejecting call")
      this.channel.push("call_rejected", {})
      this.cleanup()
    })

    this.handleEvent("end_call", () => {
      console.log("[VideoCall] Ending call")
      this.channel.push("call_ended", {})
      this.cleanup()
    })
  },

  async startCall() {
    try {
      // CRITICAL FOR MOBILE: Create and resume AudioContext FIRST, during user interaction
      if (!this.audioContext) {
        try {
          this.audioContext = new (window.AudioContext || window.webkitAudioContext)()
          console.log("[VideoCall] Created AudioContext during Start Call click, state:", this.audioContext.state)
        } catch (err) {
          console.error("[VideoCall] Error creating AudioContext:", err)
        }
      }

      // Resume AudioContext during user interaction (required for mobile)
      if (this.audioContext && this.audioContext.state === 'suspended') {
        await this.audioContext.resume()
        console.log("[VideoCall] ✅ AudioContext resumed during Start Call click, state:", this.audioContext.state)
      }

      // Set flag that user initiated call (for mobile audio)
      this.userAcceptedCall = true

      // Get local media stream
      this.localStream = await navigator.mediaDevices.getUserMedia({
        video: true,
        audio: true
      })
      console.log("[VideoCall] Local stream obtained:", this.localStream.getTracks())

      // Log and verify track states
      this.localStream.getTracks().forEach(track => {
        console.log(`[VideoCall] Local ${track.kind} track: enabled=${track.enabled}, muted=${track.muted}, readyState=${track.readyState}`)
        if (track.kind === 'audio' && track.muted) {
          console.warn("[VideoCall] ⚠️ Audio track is muted! Microphone may not be working.")
        }
      })

      // Display local video
      const localVideo = document.getElementById("local-video")
      if (localVideo) {
        localVideo.srcObject = this.localStream
        localVideo.muted = true  // Must be muted to prevent feedback

        // Explicitly play local video
        localVideo.play().catch(error => {
          console.error("[VideoCall] Error playing local video:", error)
        })
        console.log("[VideoCall] Local video stream attached to element")
      } else {
        console.error("[VideoCall] Local video element not found!")
      }

      // Create peer connection
      this.createPeerConnection()

      // Add local stream to peer connection
      this.localStream.getTracks().forEach(track => {
        console.log(`[VideoCall] Adding ${track.kind} track to peer connection:`, track.enabled)
        this.peerConnection.addTrack(track, this.localStream)
      })

      // Create and send offer
      const offer = await this.peerConnection.createOffer()
      await this.peerConnection.setLocalDescription(offer)

      console.log("[VideoCall] Sending offer")
      this.channel.push("webrtc_offer", { offer: offer })
      this.channel.push("call_initiated", {})

    } catch (error) {
      console.error("[VideoCall] Error starting call:", error)
      this.pushEvent("call_error", { error: error.message })
      this.cleanup()
    }
  },

  async acceptCall() {
    try {
      // CRITICAL FOR MOBILE: Create and resume AudioContext FIRST, during user interaction
      if (!this.audioContext) {
        try {
          this.audioContext = new (window.AudioContext || window.webkitAudioContext)()
          console.log("[VideoCall] Created AudioContext during Accept click, state:", this.audioContext.state)
        } catch (err) {
          console.error("[VideoCall] Error creating AudioContext:", err)
        }
      }

      // Resume AudioContext during user interaction (required for mobile)
      if (this.audioContext && this.audioContext.state === 'suspended') {
        await this.audioContext.resume()
        console.log("[VideoCall] ✅ AudioContext resumed during Accept click, state:", this.audioContext.state)
      }

      // Set flag that we're expecting remote audio (for when it arrives)
      this.userAcceptedCall = true

      // Get local media stream
      this.localStream = await navigator.mediaDevices.getUserMedia({
        video: true,
        audio: true
      })
      console.log("[VideoCall] Local stream obtained for accept:", this.localStream.getTracks())

      // Log and verify track states
      this.localStream.getTracks().forEach(track => {
        console.log(`[VideoCall] Local ${track.kind} track: enabled=${track.enabled}, muted=${track.muted}, readyState=${track.readyState}`)
        if (track.kind === 'audio' && track.muted) {
          console.warn("[VideoCall] ⚠️ Audio track is muted! Microphone may not be working.")
        }
      })

      // Display local video
      const localVideo = document.getElementById("local-video")
      if (localVideo) {
        localVideo.srcObject = this.localStream
        localVideo.muted = true  // Must be muted to prevent feedback

        // Explicitly play local video
        localVideo.play().catch(error => {
          console.error("[VideoCall] Error playing local video:", error)
        })
        console.log("[VideoCall] Local video stream attached (accept)")
      } else {
        console.error("[VideoCall] Local video element not found (accept)!")
      }

      // Create peer connection and add tracks
      this.createPeerConnection()
      this.localStream.getTracks().forEach(track => {
        console.log(`[VideoCall] Adding ${track.kind} track to peer connection:`, track.enabled)
        this.peerConnection.addTrack(track, this.localStream)
      })
      console.log("[VideoCall] Added local tracks to peer connection")

      // Notify admin that call was accepted
      this.channel.push("call_accepted", {})
      console.log("[VideoCall] Sent call_accepted to channel")

      // If there's a pending offer, process it now
      if (this.pendingOffer) {
        console.log("[VideoCall] Processing pending offer")
        await this.handleOffer(this.pendingOffer)
        this.pendingOffer = null
      }

    } catch (error) {
      console.error("[VideoCall] Error accepting call:", error)
      this.pushEvent("call_error", { error: error.message })
      this.cleanup()
    }
  },

  async handleOffer(offer) {
    try {
      // Peer connection should already exist (created in acceptCall or startCall)
      if (!this.peerConnection) {
        console.error("[VideoCall] No peer connection exists when handling offer!")
        throw new Error("No peer connection")
      }

      // Set remote description
      await this.peerConnection.setRemoteDescription(new RTCSessionDescription(offer))
      console.log("[VideoCall] Remote description set from offer")

      // Process any queued ICE candidates now that remote description is set
      if (this.pendingIceCandidates.length > 0) {
        console.log(`[VideoCall] Processing ${this.pendingIceCandidates.length} queued ICE candidates`)
        for (const candidate of this.pendingIceCandidates) {
          try {
            await this.peerConnection.addIceCandidate(new RTCIceCandidate(candidate))
          } catch (err) {
            console.error("[VideoCall] Error adding queued ICE candidate:", err)
          }
        }
        this.pendingIceCandidates = []
      }

      // Create and send answer
      const answer = await this.peerConnection.createAnswer()
      await this.peerConnection.setLocalDescription(answer)

      console.log("[VideoCall] Sending answer")
      this.channel.push("webrtc_answer", { answer: answer })

    } catch (error) {
      console.error("[VideoCall] Error handling offer:", error)
      this.pushEvent("call_error", { error: error.message })
    }
  },

  async handleAnswer(answer) {
    try {
      await this.peerConnection.setRemoteDescription(new RTCSessionDescription(answer))
      console.log("[VideoCall] Remote description set from answer")

      // Process any queued ICE candidates now that remote description is set
      if (this.pendingIceCandidates.length > 0) {
        console.log(`[VideoCall] Processing ${this.pendingIceCandidates.length} queued ICE candidates`)
        for (const candidate of this.pendingIceCandidates) {
          try {
            await this.peerConnection.addIceCandidate(new RTCIceCandidate(candidate))
          } catch (err) {
            console.error("[VideoCall] Error adding queued ICE candidate:", err)
          }
        }
        this.pendingIceCandidates = []
      }
    } catch (error) {
      console.error("[VideoCall] Error handling answer:", error)
      this.pushEvent("call_error", { error: error.message })
    }
  },

  async handleIceCandidate(candidate) {
    try {
      if (candidate) {
        if (this.peerConnection && this.peerConnection.remoteDescription) {
          // Peer connection is ready, add candidate immediately
          await this.peerConnection.addIceCandidate(new RTCIceCandidate(candidate))
          console.log("[VideoCall] ICE candidate added")
        } else {
          // Peer connection not ready yet, queue the candidate
          console.log("[VideoCall] Queueing ICE candidate until peer connection is ready")
          this.pendingIceCandidates.push(candidate)
        }
      }
    } catch (error) {
      console.error("[VideoCall] Error adding ICE candidate:", error)
    }
  },

  createPeerConnection() {
    // STUN server for NAT traversal
    const configuration = {
      iceServers: [
        { urls: 'stun:stun.l.google.com:19302' },
        { urls: 'stun:stun1.l.google.com:19302' }
      ]
    }

    this.peerConnection = new RTCPeerConnection(configuration)

    // Handle ICE candidates
    this.peerConnection.onicecandidate = (event) => {
      if (event.candidate) {
        console.log("[VideoCall] Sending ICE candidate")
        this.channel.push("ice_candidate", { candidate: event.candidate })
      }
    }

    // Handle remote stream
    this.peerConnection.ontrack = (event) => {
      console.log("[VideoCall] Received remote track:", event.track.kind, "enabled:", event.track.enabled, "muted:", event.track.muted)
      console.log("[VideoCall] Remote stream:", event.streams[0])

      const remoteVideo = document.getElementById("remote-video")
      if (remoteVideo && event.streams[0]) {
        // Store the stream for later use
        if (!this.remoteStream) {
          this.remoteStream = event.streams[0]
        }

        remoteVideo.srcObject = event.streams[0]

        // Log all tracks in the stream
        const tracks = event.streams[0].getTracks()
        console.log("[VideoCall] Stream has", tracks.length, "tracks:")
        tracks.forEach(track => {
          console.log(`  - ${track.kind}: enabled=${track.enabled}, muted=${track.muted}, readyState=${track.readyState}`)
        })

        // Explicitly enable audio and play the video
        remoteVideo.muted = false
        remoteVideo.volume = 1.0
        remoteVideo.playsInline = true  // Required for iOS
        remoteVideo.setAttribute('playsinline', '')  // iOS requires this attribute
        remoteVideo.setAttribute('webkit-playsinline', '')  // Older iOS

        // CRITICAL FOR MOBILE: Play audio immediately
        const playAudio = async () => {
          // AudioContext should already be created and resumed during Accept click
          // But double-check just in case
          if (this.audioContext && this.audioContext.state === 'suspended') {
            await this.audioContext.resume()
            console.log("[VideoCall] AudioContext resumed (late), state:", this.audioContext.state)
          }

          // Play the video - this MUST happen close to user interaction for mobile
          try {
            await remoteVideo.play()
            console.log("[VideoCall] ✅ Remote video playing with audio, volume:", remoteVideo.volume, "muted:", remoteVideo.muted)

            // If we're on mobile and user accepted call, extra logging
            if (this.userAcceptedCall) {
              console.log("[VideoCall] 🔊 Mobile audio should now work (AudioContext unlocked during Accept)")
            }
          } catch (error) {
            console.error("[VideoCall] ❌ Error playing remote video:", error.name, error.message)
          }
        }

        // Try to play immediately
        playAudio().then(() => {
          console.log("[VideoCall] Remote video playing with audio enabled, volume:", remoteVideo.volume, "muted:", remoteVideo.muted)

          // Check if audio is actually present
          const audioTracks = event.streams[0].getAudioTracks()
          console.log("[VideoCall] Audio tracks in stream:", audioTracks.length)
          if (audioTracks.length === 0) {
            console.error("[VideoCall] ⚠️ NO AUDIO TRACKS IN REMOTE STREAM!")
          } else {
            audioTracks.forEach((track, index) => {
              console.log(`[VideoCall] Audio track ${index}:`, {
                kind: track.kind,
                enabled: track.enabled,
                muted: track.muted,
                readyState: track.readyState,
                label: track.label
              })

              // If track is muted at source, this is a hardware/system issue
              if (track.muted) {
                console.error(`[VideoCall] ⚠️ Audio track ${index} is MUTED at the source! This means the remote device's microphone is muted or not working.`)
              }
            })

            // Try to enable audio by creating and resuming an AudioContext
            try {
              if (!this.audioContext) {
                this.audioContext = new (window.AudioContext || window.webkitAudioContext)()
              }
              if (this.audioContext.state === 'suspended') {
                this.audioContext.resume().then(() => {
                  console.log("[VideoCall] AudioContext resumed")
                })
              }
            } catch (err) {
              console.error("[VideoCall] Error with AudioContext:", err)
            }
          }
        }).catch(error => {
          console.error("[VideoCall] Error playing remote video:", error)
        })
      } else {
        console.error("[VideoCall] Remote video element not found or no stream!")
      }
    }

    // Handle connection state changes
    this.peerConnection.onconnectionstatechange = () => {
      console.log("[VideoCall] Connection state:", this.peerConnection.connectionState)
      if (this.peerConnection.connectionState === "connected") {
        this.pushEvent("call_connected", {})
      } else if (this.peerConnection.connectionState === "failed" ||
                 this.peerConnection.connectionState === "disconnected") {
        this.pushEvent("call_disconnected", {})
      }
    }
  },

  updated() {
    // CRITICAL FIX: When device selection changes in LiveView, update the channel
    const newDeviceId = this.el.dataset.deviceId
    if (newDeviceId && newDeviceId !== this.deviceId) {
      console.log(`[VideoCall] ⚠️  Device changed from ${this.deviceId} to ${newDeviceId} - reconnecting channel`)

      // Leave old channel
      if (this.channel) {
        this.channel.leave()
      }

      // Disconnect old socket to prevent resource leak
      if (this.socket) {
        this.socket.disconnect()
        console.log("[VideoCall] 🔌 Disconnected old socket")
      }

      // Update device ID
      this.deviceId = newDeviceId

      // Create new socket and channel for the new device
      const socketParams = this.isAdmin
        ? { current_user_id: this.el.dataset.userId }
        : { device_uuid: this.el.dataset.deviceUuid }

      this.socket = new Socket("/socket", { params: socketParams })
      this.socket.connect()

      this.channel = this.socket.channel(`video_call:${this.deviceId}`, {})
      this.channel.join()
        .receive("ok", () => {
          console.log(`[VideoCall] ✅ Switched to device ${this.deviceId} channel`)
        })
        .receive("error", (resp) => {
          console.error("[VideoCall] Unable to join new device channel", resp)
        })

      // Re-setup channel listeners for new channel
      this.setupChannelListeners()
    }
  },

  setupChannelListeners() {
    // Setup all channel event listeners
    this.channel.on("call_initiated", () => {
      console.log("[VideoCall] Incoming call")
    })

    this.channel.on("call_accepted", () => {
      console.log("[VideoCall] Call accepted by remote")
    })

    this.channel.on("call_rejected", () => {
      console.log("[VideoCall] Call rejected by remote")
      this.cleanup()
    })

    this.channel.on("call_ended", () => {
      console.log("[VideoCall] Call ended by remote")
      this.cleanup()
    })

    this.channel.on("webrtc_offer", ({ offer }) => {
      console.log("[VideoCall] Received WebRTC offer")
      // IMPORTANT: Always store the offer and wait for user to accept call
      // This ensures we get media stream before processing the offer
      console.log("[VideoCall] Storing offer until call is accepted")
      this.pendingOffer = offer
    })

    this.channel.on("webrtc_answer", ({ answer }) => {
      console.log("[VideoCall] Received WebRTC answer")
      this.handleAnswer(answer)
    })

    this.channel.on("ice_candidate", ({ candidate }) => {
      console.log("[VideoCall] Received ICE candidate")
      this.handleIceCandidate(candidate)
    })
  },

  cleanup() {
    console.log("[VideoCall] Cleaning up")

    // Stop local stream
    if (this.localStream) {
      this.localStream.getTracks().forEach(track => track.stop())
      this.localStream = null
    }

    // Close peer connection
    if (this.peerConnection) {
      this.peerConnection.close()
      this.peerConnection = null
    }

    // Clear pending state
    this.pendingOffer = null
    this.pendingIceCandidates = []
    this.userAcceptedCall = false

    // Clear video elements
    const localVideo = document.getElementById("local-video")
    const remoteVideo = document.getElementById("remote-video")
    if (localVideo) localVideo.srcObject = null
    if (remoteVideo) remoteVideo.srcObject = null
  },

  destroyed() {
    this.cleanup()

    // Leave channel
    if (this.channel) {
      this.channel.leave()
    }

    // Disconnect socket to prevent resource leak
    if (this.socket) {
      this.socket.disconnect()
      console.log("[VideoCall] 🔌 Socket disconnected on hook destruction")
    }
  }
}

const csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
  hooks: {...colocatedHooks, ...Hooks},
})

// Show progress bar on live navigation and form submits
topbar.config({barColors: {0: "#29d"}, shadowColor: "rgba(0, 0, 0, .3)"})
window.addEventListener("phx:page-loading-start", _info => topbar.show(300))
window.addEventListener("phx:page-loading-stop", _info => topbar.hide())

// connect if there are any LiveViews on the page
liveSocket.connect()

// expose liveSocket on window for web console debug logs and latency simulation:
// >> liveSocket.enableDebug()
// >> liveSocket.enableLatencySim(1000)  // enabled for duration of browser session
// >> liveSocket.disableLatencySim()
window.liveSocket = liveSocket

// The lines below enable quality of life phoenix_live_reload
// development features:
//
//     1. stream server logs to the browser console
//     2. click on elements to jump to their definitions in your code editor
//
if (process.env.NODE_ENV === "development") {
  window.addEventListener("phx:live_reload:attached", ({detail: reloader}) => {
    // Enable server log streaming to client.
    // Disable with reloader.disableServerLogs()
    reloader.enableServerLogs()

    // Open configured PLUG_EDITOR at file:line of the clicked element's HEEx component
    //
    //   * click with "c" key pressed to open at caller location
    //   * click with "d" key pressed to open at function component definition location
    let keyDown
    window.addEventListener("keydown", e => keyDown = e.key)
    window.addEventListener("keyup", e => keyDown = null)
    window.addEventListener("click", e => {
      if(keyDown === "c"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtCaller(e.target)
      } else if(keyDown === "d"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtDef(e.target)
      }
    }, true)

    window.liveReloader = reloader
  })
}

