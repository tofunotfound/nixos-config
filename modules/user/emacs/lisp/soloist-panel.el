;;; soloist-panel.el --- Lightweight Soloist control panel, MPRIS and WebSocket client -*- lexical-binding: t; -*-

;;; Commentary:
;; soloist-panel is a small, dependency-free control panel backed by Soloist.
;;
;; The panel talks to Soloist's local WebSocket API directly from Elisp
;; and exports an MPRIS player (org.mpris.MediaPlayer2.spotify) over
;; Emacs' built-in D-Bus support, so playerctl, status bars and desktop
;; media widgets can see and control the same playback.
;;
;; Start with M-x soloist-panel-open.  If Soloist is not running, the
;; panel starts it with `--ws 127.0.0.1:0'.  If it is running without
;; the WebSocket API, press R in the panel (or run
;; `soloist-panel-restart-soloist') to restart it with `--ws'.
;; Press c in the panel to toggle the large cover-only view, and Q to
;; show or hide the upcoming queue inside the panel buffer.
;; Press S to open settings and edit the device name or connect address,
;; toggle cover art and auto-start, or rebind panel shortcuts.  Settings
;; are saved in `~/.emacs.d/soloist-panel/config.el'; the former config
;; under ~/.config is migrated automatically.

;;; Code:

(require 'cl-lib)
(require 'json)
(require 'dbus)
(require 'subr-x)

(defgroup soloist-panel nil
  "soloist-panel: lightweight control panel for Soloist."
  :group 'multimedia)

(defcustom soloist-panel-soloist-program nil
  "Path to the soloist executable.
When nil, \"soloist\" is looked up in `exec-path'."
  :type '(choice (const :tag "Find in PATH" nil) file))

(defconst soloist-panel--default-device-name "soloist-panel"
  "Default Spotify Connect device name used when the panel starts Soloist.")

(defconst soloist-panel--default-connect-address "auto"
  "Default address used to connect to a running Soloist WebSocket API.
The value \"auto\" reads ws.addr and ws.port from the Soloist data
directory; otherwise use HOST:PORT.")

(defcustom soloist-panel-device-name soloist-panel--default-device-name
  "Spotify Connect device name used when the panel starts Soloist."
  :type 'string)

(defcustom soloist-panel-ws-bind "127.0.0.1:0"
  "Address passed to soloist --ws when the panel starts Soloist.
Port 0 asks Soloist to choose a free port and write it to ws.port."
  :type 'string)

(defcustom soloist-panel-connect-address soloist-panel--default-connect-address
  "Address used when the panel connects to an already running Soloist.
\"auto\" reads ws.addr and ws.port from `soloist-panel-data-dir';
HOST:PORT connects to a specific WebSocket API endpoint instead."
  :type 'string)

(defcustom soloist-panel-data-dir
  (expand-file-name "soloist" (or (getenv "XDG_DATA_HOME") "~/.local/share"))
  "Soloist data directory (where ws.addr, ws.port and soloist.pid live)."
  :type 'directory)

(defcustom soloist-panel-cache-dir
  (expand-file-name "soloist-panel" (or (getenv "XDG_CACHE_HOME") "~/.cache"))
  "Directory used to cache cover art."
  :type 'directory)

(defcustom soloist-panel-cover-cache-max 100
  "Maximum number of downloaded cover files to keep on disk."
  :type 'integer)

(defcustom soloist-panel-config-file
  (expand-file-name "soloist-panel/config.el" user-emacs-directory)
  "File used to persist panel settings."
  :type 'file)

(defconst soloist-panel--legacy-config-file
  (expand-file-name "soloist-panel/config.el"
                    (or (getenv "XDG_CONFIG_HOME") "~/.config"))
  "Old panel config location, migrated on first load.")

(defcustom soloist-panel-log-file
  (expand-file-name "soloist-panel.log"
                    (or (getenv "XDG_STATE_HOME") "~/.local/state"))
  "Log file used when the panel starts Soloist."
  :type 'file)

(defcustom soloist-panel-cover-size 300
  "Fallback cover art size in pixels when the window size is unavailable."
  :type 'integer)

(defconst soloist-panel--player-name "soloist-panel"
  "User-facing name shown in the panel and MPRIS.")

(defconst soloist-panel--buffer-name "*soloist-panel*"
  "Default buffer name for the panel.
The panel is located by its buffer-local role and major mode, not by
name, so it can be renamed freely.")
(defconst soloist-panel--queue-size 5
  "Number of upcoming tracks shown in the queue section.")
(defconst soloist-panel--service "org.mpris.MediaPlayer2.spotify")
(defconst soloist-panel--path "/org/mpris/MediaPlayer2")
(defconst soloist-panel--root-interface "org.mpris.MediaPlayer2")
(defconst soloist-panel--player-interface "org.mpris.MediaPlayer2.Player")
(defconst soloist-panel--properties-interface "org.freedesktop.DBus.Properties")
(defconst soloist-panel--introspect-interface "org.freedesktop.DBus.Introspectable")
(defconst soloist-panel--peer-interface "org.freedesktop.DBus.Peer")

;;; Shared state

(defvar soloist-panel--device-name nil
  "Device name reported by the last auth_state event, or nil.")
(defvar soloist-panel--auth-active nil
  "Non-nil when auth_state reported this device as active.")
(defvar soloist-panel--playback nil
  "Last playback_state event, trimmed to the fields the panel uses.")
(defvar soloist-panel--position nil
  "Position anchor plist (:pos-ms :timestamp-ms :speed).")
(defvar soloist-panel--connected nil
  "Non-nil while the WebSocket handshake is complete.")
(defvar soloist-panel--connection-state 'disconnected
  "One of `disconnected', `connecting' or `open'.")
(defvar soloist-panel--last-error nil
  "Human-readable connection/problem message, or nil.")
(defvar soloist-panel--last-command-error nil
  "Last error reported by Soloist for a command.")
(defvar soloist-panel--last-start-attempt 0
  "Float time of the last automatic Soloist start attempt.")
(defvar soloist-panel--track-uri nil)
(defvar soloist-panel--track-id "/org/mpris/MediaPlayer2/TrackList/NoTrack")

(defvar soloist-panel--cover-url nil)
(defvar soloist-panel--cover-file nil)
(defvar soloist-panel--cover-failed nil)
(defvar soloist-panel--cover-download-url nil)
(defvar soloist-panel--cover-process nil)
(defvar soloist-panel--cover-tmp nil)
(defvar soloist-panel--rendered-image nil
  "Cover image object currently displayed in the panel, if any.")
(defvar soloist-panel--rendered-image-file nil)
(defvar soloist-panel--rendered-image-size nil)

(defvar soloist-panel--ws-process nil)
(defvar soloist-panel--rx "")
(defvar soloist-panel--ws-handshake nil)
(defvar soloist-panel--ws-frag nil)
(defvar soloist-panel--tick-timer nil)

(defvar soloist-panel--dbus-objects nil)
(defvar soloist-panel--dbus-registered nil)
(defvar soloist-panel--last-mpris-props nil)
(defvar soloist-panel--cover-only nil
  "Non-nil when the panel shows only a large cover.")
(defvar soloist-panel--show-hints t
  "Non-nil when the key hints are shown under the player.")
(defvar soloist-panel--show-cover t
  "Non-nil when cover art is shown in the panel.")
(defvar soloist-panel--auto-start t
  "Non-nil when the panel starts Soloist instead of connecting to a running one.")
(defvar soloist-panel--keybindings nil
  "Alist of (ACTION . KEY) overriding the default panel shortcuts.")
(defvar soloist-panel--queue nil
  "Upcoming tracks trimmed to at most five (TITLE . ARTISTS) entries.")
(defvar soloist-panel--show-queue nil
  "Non-nil when the queue section is shown inside the panel.")
(defvar soloist-panel--autoplay-p nil
  "Non-nil when the current track is playing from autoplay recommendations.")
(defvar soloist-panel--queue-next nil
  "Cons (SOURCE . URI) for the first upcoming queue entry, if known.")

(defconst soloist-panel--key-specs
  '((toggle "SPC" soloist-panel-toggle "Playback" "Play / pause")
    (next "n" soloist-panel-next "Playback" "Next track")
    (previous "p" soloist-panel-previous "Playback" "Previous track")
    (seek-forward "f" soloist-panel-seek-forward "Playback"
                  "Seek forward 5 seconds")
    (seek-backward "b" soloist-panel-seek-backward "Playback"
                   "Seek backward 5 seconds")
    (seek-forward-15 "]" soloist-panel-seek-forward-15 "Playback"
                     "Seek forward 15 seconds")
    (seek-backward-15 "[" soloist-panel-seek-backward-15 "Playback"
                      "Seek backward 15 seconds")
    (volume-up "+" soloist-panel-volume-up "Sound" "Volume up")
    (volume-down "-" soloist-panel-volume-down "Sound" "Volume down")
    (shuffle "s" soloist-panel-toggle-shuffle "Sound" "Toggle shuffle")
    (repeat "r" soloist-panel-cycle-repeat "Sound" "Cycle repeat mode")
    (activate "a" soloist-panel-activate "Device" "Make Soloist active")
    (deactivate "d" soloist-panel-deactivate "Device" "Make Soloist inactive")
    (cover-only "c" soloist-panel-toggle-cover-only "View"
                "Toggle cover-only view")
    (queue "Q" soloist-panel-toggle-queue "View" "Show / hide queue")
    (hints "?" soloist-panel-toggle-hints "View" "Show / hide key hints")
    (settings "S" soloist-panel-open-settings "View" "Open settings")
    (quit "q" quit-window "View" "Hide panel")
    (reconnect "g" soloist-panel-reconnect "Connection"
               "Reconnect to player")
    (restart "R" soloist-panel-restart-soloist "Connection"
             "Restart local player with WebSocket"))
  "Panel shortcuts as (ID DEFAULT-KEY COMMAND GROUP LABEL).")

(defconst soloist-panel--key-aliases
  '((seek-forward . "<right>")
    (seek-backward . "<left>")
    (seek-forward-15 . ">")
    (seek-backward-15 . "<")
    (volume-up . "=")
    (volume-up . "<up>")
    (volume-down . "<down>"))
  "Extra fixed keys kept for convenience alongside the editable shortcuts.")

(defconst soloist-panel--key-groups
  '("Playback" "Sound" "Device" "View" "Connection")
  "Ordered groups used by the settings and keybinding menus.")

(defconst soloist-panel--settings-buffer-name "*soloist-panel-settings*"
  "Default buffer name for the settings menu.
The settings buffer is tracked by role, so it can be renamed freely.")

(defconst soloist-panel--keys-buffer-name "*soloist-panel-keys*"
  "Default buffer name for the key bindings menu.
The key bindings buffer is tracked by role, so it can be renamed freely.")

(defvar soloist-panel--buffer-role nil
  "Role of the current soloist-panel buffer.
One of `panel', `settings', or `keys'.")
(make-variable-buffer-local 'soloist-panel--buffer-role)

(defun soloist-panel--find-buffer (role)
  "Return the live soloist-panel buffer for ROLE, regardless of its name."
  (let ((buf
         (cl-find-if
          (lambda (candidate)
            (and (buffer-live-p candidate)
                 (with-current-buffer candidate
                   (or (eq soloist-panel--buffer-role role)
                       (pcase role
                         ('panel
                          (and (fboundp 'soloist-panel-mode)
                               (derived-mode-p 'soloist-panel-mode)))
                         ('settings
                          (and (fboundp 'soloist-panel-settings-mode)
                               (derived-mode-p 'soloist-panel-settings-mode)))
                         ('keys
                          (and (fboundp 'soloist-panel-keys-mode)
                               (derived-mode-p 'soloist-panel-keys-mode))))))))
          (buffer-list))))
    (when buf
      (with-current-buffer buf
        (setq-local soloist-panel--buffer-role role)))
    buf))

(defun soloist-panel--panel-buffer ()
  "Return the live panel buffer, or nil.  Its name is irrelevant."
  (soloist-panel--find-buffer 'panel))

(defun soloist-panel--settings-buffer ()
  "Return the live settings buffer, or nil.  Its name is irrelevant."
  (soloist-panel--find-buffer 'settings))

(defun soloist-panel--keys-buffer ()
  "Return the live key bindings buffer, or nil.  Its name is irrelevant."
  (soloist-panel--find-buffer 'keys))

(defun soloist-panel--normalize-key (key)
  "Return normalized key description for KEY string, or nil when invalid."
  (when (stringp key)
    (let ((trimmed (string-trim key)))
      (when (and (not (string-empty-p trimmed))
                 (or (not (fboundp 'key-valid-p))
                     (ignore-errors (key-valid-p trimmed))))
        (let ((parsed (ignore-errors (kbd trimmed))))
          (when (and parsed (not (equal parsed [])))
            (let ((description (ignore-errors (key-description parsed))))
              (unless (or (null description)
                          (string-empty-p description))
                description))))))))

(defun soloist-panel--key-spec (id)
  "Return the key spec entry for action ID, if any."
  (assq id soloist-panel--key-specs))

(defun soloist-panel--effective-key (id)
  "Return the current key description for action ID."
  (or (cdr (assq id soloist-panel--keybindings))
      (nth 1 (soloist-panel--key-spec id))))

(defun soloist-panel--key-in-use (key &optional ignore-id)
  "Return the action ID currently using KEY, or `reserved'.
Ignore IGNORE-ID while checking. Return nil when KEY is free."
  (let ((parsed (ignore-errors (kbd key))))
    (when (and parsed (not (equal parsed [])))
      (cond
       ((equal parsed (kbd "RET")) 'reserved)
       ((cl-loop for spec in soloist-panel--key-specs
                 for id = (car spec)
                 for current = (ignore-errors
                                 (kbd (soloist-panel--effective-key id)))
                 when (and (not (eq id ignore-id))
                           (equal parsed current))
                 return id))
       ((cl-loop for alias in soloist-panel--key-aliases
                 for id = (car alias)
                 for current = (ignore-errors (kbd (cdr alias)))
                 when (and (not (eq id ignore-id))
                           (equal parsed current))
                 return id))))))

(defun soloist-panel--key-label (id)
  "Return a human-readable description for action ID."
  (or (nth 4 (soloist-panel--key-spec id)) (symbol-name id)))

;;; Small helpers

(defun soloist-panel--json-get (alist &rest keys)
  "Read nested KEYS from JSON ALIST; return nil when anything is missing."
  (let ((cur alist))
    (dolist (key keys)
      (setq cur (and (listp cur) (alist-get key cur nil nil #'equal))))
    cur))

(defun soloist-panel--json-true-p (value)
  "Return non-nil when VALUE represents JSON true."
  (and value (not (eq value :false)) (not (null value))))

(defun soloist-panel--read-file (file)
  "Return trimmed contents of FILE, or nil if unreadable."
  (when (file-readable-p file)
    (ignore-errors
      (with-temp-buffer
        (insert-file-contents file)
        (string-trim (buffer-string))))))

(defun soloist-panel--pid ()
  "Return the PID from Soloist's pid file, or nil."
  (let ((s (soloist-panel--read-file
            (expand-file-name "soloist.pid" soloist-panel-data-dir))))
    (and s (string-match-p "\\`[0-9]+\\'" s) (string-to-number s))))

(defun soloist-panel--soloist-running-p ()
  "Return non-nil if Soloist's pid file points at a live process."
  (let ((pid (soloist-panel--pid)))
    (and pid (> pid 0) (file-directory-p (format "/proc/%d" pid)))))

(defun soloist-panel--data-ws-address ()
  "Return (HOST . PORT) from Soloist's ws.addr/ws.port files, or nil."
  (let ((addr (soloist-panel--read-file
               (expand-file-name "ws.addr" soloist-panel-data-dir)))
        (port (soloist-panel--read-file
               (expand-file-name "ws.port" soloist-panel-data-dir))))
    (when (and addr port (string-match-p "\\`[0-9]+\\'" port)
               (> (string-to-number port) 0))
      (cons addr (string-to-number port)))))

(defun soloist-panel--parse-connect-address (address)
  "Parse ADDRESS as (HOST . PORT), or return nil for auto/invalid values.
Accepts HOST:PORT and bracketed [IPv6]:PORT."
  (when (stringp address)
    (let ((value (string-trim address)))
      (cond
       ((or (string-empty-p value)
            (string-equal-ignore-case value "auto"))
        nil)
       ((string-match "\\`\\[\\([^]]+\\)\\]:\\([0-9]+\\)\\'" value)
        (let ((host (match-string 1 value))
              (port (string-to-number (match-string 2 value))))
          (when (and (not (string-empty-p host)) (> port 0) (<= port 65535))
            (cons host port))))
       ((string-match "\\`\\([^:[:space:]]+\\):\\([0-9]+\\)\\'" value)
        (let ((host (match-string 1 value))
              (port (string-to-number (match-string 2 value))))
          (when (and (not (string-empty-p host)) (> port 0) (<= port 65535))
            (cons host port))))
       (t nil)))))

(defun soloist-panel--ws-address ()
  "Return (HOST . PORT) for the Soloist WebSocket API, or nil."
  (if soloist-panel--auto-start
      (soloist-panel--data-ws-address)
    (let ((address (string-trim (or soloist-panel-connect-address ""))))
      (if (or (string-empty-p address)
              (string-equal-ignore-case address "auto"))
          (soloist-panel--data-ws-address)
        (soloist-panel--parse-connect-address address)))))

;;; WebSocket wire protocol

(defun soloist-panel--ws-send-frame (opcode payload &optional fin)
  "Send a masked WebSocket frame with OPCODE and binary PAYLOAD.
FIN defaults to non-nil."
  (let* ((proc soloist-panel--ws-process)
         (payload (if (multibyte-string-p payload)
                      (encode-coding-string payload 'utf-8-unix)
                    payload))
         (len (length payload))
         (b0 (logior (if (or (null fin) fin) #x80 0) opcode))
         (mask (vector (random 256) (random 256) (random 256) (random 256)))
         (header
          (cond
           ((< len 126)
            (unibyte-string b0 (logior #x80 len)))
           ((<= len 65535)
            (unibyte-string b0 (logior #x80 126)
                            (logand (ash len -8) #xff)
                            (logand len #xff)))
           (t
            (unibyte-string b0 (logior #x80 127)
                            0 0 0 0
                            (logand (ash len -24) #xff)
                            (logand (ash len -16) #xff)
                            (logand (ash len -8) #xff)
                            (logand len #xff))))))
    (when (and proc (process-live-p proc))
      (let ((masked (make-string len 0)))
        (dotimes (i len)
          (aset masked i (logxor (aref payload i)
                                 (aref mask (mod i 4)))))
        (process-send-string
         proc
         (concat header
                 (unibyte-string (aref mask 0) (aref mask 1)
                                 (aref mask 2) (aref mask 3))
                 masked))))))

(defun soloist-panel--normalize-json (value)
  "Convert json-parse-string alist symbol keys in VALUE to strings.
Arrays and nested objects are converted recursively."
  (cond
   ((and (listp value)
         (consp (car value))
         (symbolp (car (car value))))
    ;; alist with symbol keys -> alist with string keys
    (mapcar (lambda (entry)
              (cons (symbol-name (car entry))
                    (soloist-panel--normalize-json (cdr entry))))
            value))
   ((listp value)
    ;; array (or a nil/null value)
    (mapcar #'soloist-panel--normalize-json value))
   (t value)))

(defun soloist-panel--ws-handle-message (payload)
  "Decode one WebSocket text message PAYLOAD and dispatch its event."
  (let* ((text (decode-coding-string payload 'utf-8))
         (event (condition-case err
                    (let ((parsed (json-parse-string
                                   text :object-type 'alist
                                   :array-type 'list
                                   :null-object nil
                                   :false-object :false)))
                      (soloist-panel--normalize-json parsed))
                  (error
                   (message "soloist-panel: bad JSON: %S (%s)" err text)
                   nil))))
    (when (listp event)
      (condition-case err
          (soloist-panel--handle-event event)
        (error
         (message "soloist-panel: event handler error: %S" err))))))

(defun soloist-panel--ws-handle-frame (fin opcode payload)
  "Handle a completed or fragmented WebSocket frame."
  (cond
   ((= opcode 8)                 ; close
    (let ((proc soloist-panel--ws-process))
      (setq soloist-panel--ws-process nil)
      (when (and proc (process-live-p proc))
        (ignore-errors (delete-process proc)))
      (soloist-panel--on-disconnect "Player closed the WebSocket connection")))
   ((= opcode 9)                 ; ping -> pong
    (soloist-panel--ws-send-frame 10 payload))
   ((= opcode 10) nil)           ; pong
   ((= opcode 1)                 ; text
    (if fin
        (soloist-panel--ws-handle-message payload)
      (setq soloist-panel--ws-frag (cons 1 payload))))
   ((= opcode 0)                 ; continuation
    (when (and soloist-panel--ws-frag
               (= (car soloist-panel--ws-frag) 1))
      (let ((full (concat (cdr soloist-panel--ws-frag) payload)))
        (if fin
            (progn
              (setq soloist-panel--ws-frag nil)
              (soloist-panel--ws-handle-message full))
          (setcdr soloist-panel--ws-frag full)))))
   (t nil)))

(defun soloist-panel--ws-parse-buffer ()
  "Parse as many complete WebSocket frames as possible from `soloist-panel--rx'."
  (catch 'incomplete
    (while (>= (length soloist-panel--rx) 2)
      (let* ((rx soloist-panel--rx)
             (b1 (aref rx 0))
             (b2 (aref rx 1))
             (fin (not (zerop (logand b1 #x80))))
             (opcode (logand b1 #x0f))
             (masked (not (zerop (logand b2 #x80))))
             (len0 (logand b2 #x7f))
             (pos 2)
             (plen len0))
        (cond
         ((= len0 126)
          (unless (>= (length rx) 4) (throw 'incomplete nil))
          (setq plen (+ (ash (aref rx 2) 8) (aref rx 3))
                pos 4))
         ((= len0 127)
          (unless (>= (length rx) 10) (throw 'incomplete nil))
          (setq plen 0)
          (dotimes (i 8)
            (setq plen (+ (ash plen 8) (aref rx (+ 2 i)))))
          (setq pos 10)))
        (when masked
          (unless (>= (length rx) (+ pos 4)) (throw 'incomplete nil)))
        (let* ((mask-len (if masked 4 0))
               (total (+ pos mask-len plen)))
          (unless (>= (length rx) total) (throw 'incomplete nil))
          (let ((payload (substring rx (+ pos mask-len) total)))
            (when masked
              (let ((mask (substring rx pos (+ pos 4)))
                    (copy (make-string plen 0)))
                (dotimes (i plen)
                  (aset copy i (logxor (aref payload i)
                                       (aref mask (mod i 4)))))
                (setq payload copy)))
            (setq soloist-panel--rx (substring rx total))
            (soloist-panel--ws-handle-frame fin opcode payload)))))))

(defun soloist-panel--ws-filter (proc data)
  "Process filter for the Soloist WebSocket connection PROC."
  (when (eq proc soloist-panel--ws-process)
    (setq soloist-panel--rx
          (concat soloist-panel--rx
                  (if (multibyte-string-p data)
                      (encode-coding-string data 'utf-8-unix)
                    data)))
    (if soloist-panel--ws-handshake
        (let ((end (string-match "\r\n\r\n" soloist-panel--rx)))
          (when end
            (let ((head (substring soloist-panel--rx 0 end)))
              (setq soloist-panel--rx (substring soloist-panel--rx (+ end 4)))
              (if (string-match-p "\\`HTTP/1\\.1 101" head)
                  (progn
                    (soloist-panel--ws-opened proc)
                    ;; The server usually pushes auth/playback state in the
                    ;; same packet as the 101 response; parse that tail now.
                    (when (> (length soloist-panel--rx) 0)
                      (soloist-panel--ws-parse-buffer)))
                (setq soloist-panel--ws-handshake nil)
                (setq soloist-panel--ws-process nil)
                (ignore-errors (delete-process proc))
                (soloist-panel--on-disconnect
                 "Player's WebSocket server rejected the connection")))))
      (soloist-panel--ws-parse-buffer))))

(defun soloist-panel--ws-fail (proc message-text)
  "Fail WebSocket process PROC and report MESSAGE-TEXT."
  (when (eq proc soloist-panel--ws-process)
    (setq soloist-panel--ws-process nil
          soloist-panel--ws-handshake nil)
    (ignore-errors (delete-process proc))
    (soloist-panel--on-disconnect message-text)))

(defun soloist-panel--ws-sentinel (proc event)
  "Sentinel for the Soloist WebSocket connection PROC."
  (when (eq proc soloist-panel--ws-process)
    (cond
     ((string-prefix-p "open" event)
      (let ((request (process-get proc 'soloist-panel--ws-request)))
        (when (and request (process-live-p proc))
          (condition-case err
              (progn
                (process-put proc 'soloist-panel--ws-request nil)
                (process-send-string proc request))
            (error
             (soloist-panel--ws-fail
              proc
              (format "Could not send WebSocket handshake (%s)"
                      (error-message-string err))))))))
     ((not (process-live-p proc))
      (let ((target (process-get proc 'soloist-panel--ws-target))
            (status (process-status proc))
            (detail (replace-regexp-in-string "[\n\r]+\\'" "" event)))
        (setq soloist-panel--ws-process nil
              soloist-panel--ws-handshake nil)
        (if (eq status 'failed)
            (soloist-panel--on-disconnect
             (format "Could not connect to %s (%s)"
                     (or target "player WebSocket") detail))
          (soloist-panel--on-disconnect
           (format "WebSocket connection closed (%s)" detail))))))))

(defun soloist-panel--ws-format-target (host port)
  "Format HOST and PORT as a connect address, bracketing IPv6 hosts."
  (if (string-match-p ":" host)
      (format "[%s]:%d" host port)
    (format "%s:%d" host port)))

(defun soloist-panel--ws-opened (proc)
  "Finish the WebSocket handshake on PROC."
  (when (eq proc soloist-panel--ws-process)
    (setq soloist-panel--ws-handshake nil
          soloist-panel--connection-state 'open
          soloist-panel--connected t
          soloist-panel--last-error nil
          soloist-panel--last-command-error nil
          soloist-panel--ws-frag nil)
    (dolist (cmd '("get_auth_state" "get_state" "get_queue"))
      (soloist-panel--send-command cmd))
    (soloist-panel--on-connected)))

(defun soloist-panel--ws-connect (host port)
  "Open an asynchronous WebSocket connection to HOST:PORT."
  (setq soloist-panel--connection-state 'connecting
        soloist-panel--connected nil
        soloist-panel--last-error nil
        soloist-panel--rx ""
        soloist-panel--ws-frag nil
        soloist-panel--ws-handshake t)
  (let* ((target (soloist-panel--ws-format-target host port))
         (key (base64-encode-string
               (apply #'unibyte-string
                      (cl-loop repeat 16 collect (random 256)))
               t))
         (request (format (concat "GET / HTTP/1.1\r\n"
                                  "Host: %s\r\n"
                                  "Upgrade: websocket\r\n"
                                  "Connection: Upgrade\r\n"
                                  "Sec-WebSocket-Key: %s\r\n"
                                  "Sec-WebSocket-Version: 13\r\n\r\n")
                          target key)))
    (condition-case err
        (let ((proc (make-network-process
                     :name "soloist-panel-ws"
                     :buffer nil
                     :host host
                     :service port
                     :coding 'binary
                     :noquery t
                     :nowait t
                     :filter #'soloist-panel--ws-filter
                     :sentinel #'soloist-panel--ws-sentinel)))
          (process-put proc 'soloist-panel--ws-request request)
          (process-put proc 'soloist-panel--ws-target target)
          (setq soloist-panel--ws-process proc))
      (error
       (setq soloist-panel--ws-process nil
             soloist-panel--ws-handshake nil
             soloist-panel--connection-state 'disconnected
             soloist-panel--connected nil)
       (soloist-panel--on-disconnect
        (format "Could not connect to %s (%s)"
                target (error-message-string err)))))))

(defun soloist-panel--ws-close ()
  "Close the WebSocket connection without scheduling reconnection."
  (when soloist-panel--ws-process
    (let ((proc soloist-panel--ws-process))
      (setq soloist-panel--ws-process nil)
      (ignore-errors (delete-process proc))))
  (setq soloist-panel--connection-state 'disconnected
        soloist-panel--connected nil
        soloist-panel--ws-handshake nil
        soloist-panel--rx ""
        soloist-panel--ws-frag nil))

;;; Events and state

(defun soloist-panel--pb (key)
  "Get KEY from the last playback_state."
  (and soloist-panel--playback
       (alist-get key soloist-panel--playback nil nil #'equal)))

(defun soloist-panel--item ()
  "Return the current item alist, if any."
  (soloist-panel--pb "item"))

(defun soloist-panel--item-decorations ()
  "Return current item decorations or nil."
  (soloist-panel--json-get (soloist-panel--item) "decorations"))

(defun soloist-panel--item-title-for (item)
  "Return the title for ITEM."
  (or (soloist-panel--json-get item "decorations" "identity" "name")
      (soloist-panel--json-get item "uri")
      ""))

(defun soloist-panel--item-artists-for (item)
  "Return the list of artist names for ITEM."
  (let (names)
    (dolist (creator (soloist-panel--json-get item "decorations" "creators"))
      (let ((name (soloist-panel--json-get creator "entity" "decorations" "identity" "name")))
        (when (and (stringp name) (not (string-empty-p name)))
          (push name names))))
    (nreverse names)))

(defun soloist-panel--item-title ()
  "Return the current track title."
  (soloist-panel--item-title-for (soloist-panel--item)))

(defun soloist-panel--item-artists ()
  "Return the list of current track artist names."
  (soloist-panel--item-artists-for (soloist-panel--item)))

(defun soloist-panel--item-album ()
  "Return the current album name, if any."
  (soloist-panel--json-get (soloist-panel--item) "decorations" "parent" "entity" "decorations" "identity" "name"))

(defun soloist-panel--item-uri ()
  "Return the current item URI."
  (soloist-panel--json-get (soloist-panel--item) "uri"))

(defun soloist-panel--item-duration-ms ()
  "Return current track duration in milliseconds."
  (let ((d (soloist-panel--json-get (soloist-panel--item) "decorations" "playback" "duration_ms")))
    (if (numberp d) (max 0 (round d)) 0)))

(defun soloist-panel--item-covers ()
  "Return cover entries for the current item."
  (let ((c (soloist-panel--json-get (soloist-panel--item) "decorations" "visual_identity" "cover")))
    (if (listp c) c nil)))

(defun soloist-panel--cover-url-for-item ()
  "Choose the best cover URL for the current item."
  (let ((covers (soloist-panel--item-covers))
        (sizes '("large" "xlarge" "default" "small")))
    (or (cl-loop for wanted in sizes
                 for found = (cl-find-if
                              (lambda (c) (equal (soloist-panel--json-get c "size") wanted))
                              covers)
                 when found return (soloist-panel--json-get found "url"))
        (soloist-panel--json-get (car covers) "url"))))

(defun soloist-panel--status ()
  "Return Soloist's playback status string."
  (or (soloist-panel--pb "status") "idle"))

(defun soloist-panel--playing-p ()
  "Return non-nil when Soloist reports playing."
  (equal (soloist-panel--status) "playing"))

(defun soloist-panel--volume ()
  "Return volume as a number 0..100."
  (let ((v (soloist-panel--pb "volume")))
    (if (numberp v) (max 0 (min 100 (round v))) 0)))

(defun soloist-panel--options ()
  "Return the options alist."
  (or (soloist-panel--pb "options") nil))

(defun soloist-panel--shuffle-p ()
  "Return non-nil when shuffle is enabled."
  (soloist-panel--json-true-p (soloist-panel--json-get (soloist-panel--options) "shuffle")))

(defun soloist-panel--repeat ()
  "Return repeat mode: \"off\", \"context\" or \"track\"."
  (let ((r (soloist-panel--json-get (soloist-panel--options) "repeat")))
    (if (member r '("off" "context" "track")) r "off")))

(defun soloist-panel--context ()
  "Return the playback context alist, if any."
  (soloist-panel--pb "context"))

(defun soloist-panel--context-uri ()
  "Return context URI, if any."
  (soloist-panel--json-get (soloist-panel--context) "uri"))

(defun soloist-panel--context-name ()
  "Return context display name."
  (soloist-panel--json-get (soloist-panel--context) "decorations" "identity" "name"))

(defun soloist-panel--context-type ()
  "Return context entity type string."
  (soloist-panel--json-get (soloist-panel--context) "entity_type"))

(defun soloist-panel--context-artist-id ()
  "Return the artist id for an artist-backed context, if any."
  (let ((uri (soloist-panel--context-uri)))
    (when (stringp uri)
      (cond
       ((string-match
         "\\`spotify:list:popular-release-segments-main-roles:artist_\\([A-Za-z0-9]+\\)"
         uri)
        (match-string 1 uri))
       ((string-match "\\`spotify:artist:\\([A-Za-z0-9]+\\)" uri)
        (match-string 1 uri))))))

(defun soloist-panel--context-artist-name (id)
  "Return the artist name for context artist ID."
  (or (let ((want (concat "spotify:artist:" id)))
        (cl-loop for creator in (soloist-panel--json-get
                                 (soloist-panel--item)
                                 "decorations" "creators")
                 for entity = (soloist-panel--json-get creator "entity")
                 for uri = (and entity (soloist-panel--json-get entity "uri"))
                 when (equal uri want)
                 return (soloist-panel--json-get
                         entity "decorations" "identity" "name")))
      (let ((name (soloist-panel--context-name)))
        (cond
         ((not (stringp name)) nil)
         ((string-match "\\`\\(.+\\) Popular\\'" name)
          (match-string 1 name))
         (t name)))))

(defun soloist-panel--recommendations-context-p ()
  "Return non-nil when the context itself describes recommendations."
  (let ((uri (soloist-panel--context-uri))
        (type (soloist-panel--context-type))
        (name (soloist-panel--context-name))
        (case-fold-search t))
    (or (and (stringp uri)
             (or (string-match-p "recommend" uri)
                 (string-match-p "\\`spotify:list:play-history" uri)))
        (and (member type '("unknown" nil ""))
             (stringp name)
             (string-match-p "recommend" name)))))

(defun soloist-panel--device-name ()
  "Return connected device name."
  (or soloist-panel--device-name
      soloist-panel-device-name))

(defun soloist-panel--active-p ()
  "Return non-nil when this Soloist is the active Connect device."
  (or (soloist-panel--json-true-p (soloist-panel--pb "is_active"))
      soloist-panel--auth-active))

(defun soloist-panel--now-ms ()
  "Return current wall-clock time in milliseconds."
  (round (* 1000 (float-time))))

(defun soloist-panel--set-position (pos)
  "Store position anchor POS (JSON alist)."
  (when (listp pos)
    (let ((ms (soloist-panel--json-get pos "position_ms"))
          (ts (soloist-panel--json-get pos "timestamp_ms"))
          (speed (soloist-panel--json-get pos "speed")))
      (setq soloist-panel--position
            (list :pos-ms (if (numberp ms) (max 0 (round ms)) 0)
                  :timestamp-ms (if (numberp ts) (round ts) (soloist-panel--now-ms))
                  :speed (if (numberp speed) (float speed) 0.0))))))

(defun soloist-panel--current-position-ms ()
  "Return the locally interpolated playback position in milliseconds."
  (if (null soloist-panel--position)
      0
    (let* ((pos (max 0 (round (plist-get soloist-panel--position :pos-ms))))
           (ts (plist-get soloist-panel--position :timestamp-ms))
           (speed (or (plist-get soloist-panel--position :speed) 0.0))
           (now (soloist-panel--now-ms))
           (ms (round (+ pos (* (- now ts) speed))))
           (dur (soloist-panel--item-duration-ms)))
      (max 0 (if (> dur 0) (min dur ms) ms)))))

(defun soloist-panel--track-id ()
  "Return a stable MPRIS track id object path for the current item."
  (let ((uri (soloist-panel--item-uri)))
    (cond
     ((and (stringp uri) (not (string-empty-p uri)))
      (unless (equal uri soloist-panel--track-uri)
        (setq soloist-panel--track-uri uri
              soloist-panel--track-id
              (format "/org/spotify/track/%s" (md5 uri))))
      soloist-panel--track-id)
     (t
      (setq soloist-panel--track-uri nil
            soloist-panel--track-id
            "/org/mpris/MediaPlayer2/TrackList/NoTrack")))))

(defun soloist-panel--queue-summary (event)
  "Return at most five upcoming tracks from queue EVENT.
Each entry is a cons cell (TITLE . ARTISTS)."
  (let ((rest (alist-get "upcoming" event nil nil #'equal))
        (n 0)
        tracks)
    (while (and (consp rest) (< n soloist-panel--queue-size))
      (let* ((entry (car rest))
             (item (alist-get "item" entry nil nil #'equal)))
        (when (listp item)
          (push (cons (soloist-panel--item-title-for item)
                      (mapconcat #'identity
                                 (soloist-panel--item-artists-for item)
                                 ", "))
                tracks)
          (setq n (1+ n))))
      (setq rest (cdr rest)))
    (nreverse tracks)))

(defun soloist-panel--queue-entry-uri (entry)
  "Return the item URI for queue ENTRY, if any."
  (let ((item (alist-get "item" entry nil nil #'equal)))
    (and item (soloist-panel--json-get item "uri"))))

(defun soloist-panel--queue-autoplay-entry-p (entry)
  "Return non-nil when queue ENTRY comes from autoplay."
  (equal (alist-get "source" entry nil nil #'equal) "autoplay"))

(defun soloist-panel--queue-next-info (event)
  "Return (SOURCE . URI) for the first upcoming entry in queue EVENT."
  (let* ((entry (car (alist-get "upcoming" event nil nil #'equal)))
         (uri (and entry (soloist-panel--queue-entry-uri entry))))
    (when uri
      (cons (or (alist-get "source" entry nil nil #'equal) "") uri))))

(defun soloist-panel--queue-sync-autoplay (event)
  "Update autoplay tracking from queue EVENT.
Return non-nil when the tracked source changed."
  (let* ((previous (alist-get "previous" event nil nil #'equal))
         (upcoming (alist-get "upcoming" event nil nil #'equal))
         (old-next soloist-panel--queue-next)
         (new-next (soloist-panel--queue-next-info event))
         (current (soloist-panel--item-uri))
         (old soloist-panel--autoplay-p)
         (consumed
          (and old-next
               (let ((uri (cdr old-next)))
                 (or (equal current uri)
                     (and (not (cl-some
                                (lambda (entry)
                                  (equal uri (soloist-panel--queue-entry-uri entry)))
                                upcoming))
                          (not (cl-some
                                (lambda (entry)
                                  (equal uri (soloist-panel--queue-entry-uri entry)))
                                previous))))))))
    (cond
     ((and previous
           (soloist-panel--queue-autoplay-entry-p (car previous)))
      (setq soloist-panel--autoplay-p t))
     (consumed
      (setq soloist-panel--autoplay-p
            (and (equal (car old-next) "autoplay")
                 (or (equal current (cdr old-next))
                     (equal (car new-next) "autoplay"))))))
    (setq soloist-panel--queue-next new-next)
    (not (eq old soloist-panel--autoplay-p))))

(defun soloist-panel--queue-sync-item-autoplay ()
  "Update autoplay tracking when the current item is the queued next item."
  (let ((next soloist-panel--queue-next))
    (when (and next
               (equal (soloist-panel--item-uri) (cdr next)))
      (setq soloist-panel--autoplay-p
            (equal (car next) "autoplay")))))

(defun soloist-panel--compact-playback (event)
  "Return only the playback EVENT fields the panel actually keeps."
  (let (kept)
    (dolist (key '("status" "volume" "options" "context" "item"
                   "is_active" "position"))
      (let ((entry (assoc key event)))
        (when entry (push entry kept))))
    (nreverse kept)))

(defun soloist-panel--handle-event (event)
  "Update panel state from one decoded WebSocket EVENT."
  (let ((type (alist-get "type" event nil nil #'equal)))
    (pcase type
      ("auth_state"
       ;; Keep only the two fields used by the panel; do not retain the
       ;; whole auth payload (it can contain credentials and other data).
       (setq soloist-panel--device-name
             (alist-get "device_name" event nil nil #'equal)
             soloist-panel--auth-active
             (soloist-panel--json-true-p
              (alist-get "is_active" event nil nil #'equal)))
       (when (eq (alist-get "logged_in" event nil nil #'equal) t)
         (setq soloist-panel--last-command-error nil))
       (soloist-panel--after-state-change))
      ("playback_state"
       (let ((old-context-uri (soloist-panel--context-uri)))
         (setq soloist-panel--playback
               (soloist-panel--compact-playback event))
         (unless (equal old-context-uri (soloist-panel--context-uri))
           (setq soloist-panel--autoplay-p nil
                 soloist-panel--queue-next nil)))
       (soloist-panel--queue-sync-item-autoplay)
       (soloist-panel--set-position
        (alist-get "position" event nil nil #'equal))
       (soloist-panel--after-track-update)
       (soloist-panel--after-state-change))
      ("context_changed"
       (let ((old-context-uri (soloist-panel--context-uri))
             (context (alist-get "context" event nil nil #'equal)))
         (when soloist-panel--playback
           (setf (alist-get "context" soloist-panel--playback nil nil #'equal)
                 context)
           (unless (equal old-context-uri (soloist-panel--context-uri))
             (setq soloist-panel--autoplay-p nil
                   soloist-panel--queue-next nil)))
         (soloist-panel--after-state-change)))
      ("position_sync"
       (let ((old (soloist-panel--current-position-ms)))
         (soloist-panel--set-position (alist-get "position" event nil nil #'equal))
         (when (> (abs (- old (soloist-panel--current-position-ms))) 250)
           (soloist-panel--emit-seeked))
         (soloist-panel--refresh-progress-ui)))
      ("volume_changed"
       (when soloist-panel--playback
         (setf (alist-get "volume" soloist-panel--playback nil nil #'equal)
               (alist-get "volume" event nil nil #'equal)))
       (soloist-panel--after-state-change))
      ("options_changed"
       (when soloist-panel--playback
         (setf (alist-get "options" soloist-panel--playback nil nil #'equal)
               (alist-get "options" event nil nil #'equal)))
       (soloist-panel--after-state-change))
      ("queue_changed"
       ;; Keep only the first five upcoming tracks instead of retaining the
       ;; potentially large queue payload in memory.
       (let ((source-changed (soloist-panel--queue-sync-autoplay event)))
         (setq soloist-panel--queue (soloist-panel--queue-summary event))
         (when (and (not soloist-panel--cover-only)
                    (or source-changed soloist-panel--show-queue)
                    (buffer-live-p (soloist-panel--panel-buffer)))
           (soloist-panel--render))))
      ("device_changed"
       (when soloist-panel--playback
         (let ((active (alist-get "is_active" event nil nil #'equal)))
           (unless (eq active :not-found)
             (setf (alist-get "is_active" soloist-panel--playback nil nil #'equal)
                   active))))
       (soloist-panel--after-state-change))
      ("command_result"
       (let ((ok (alist-get "ok" event nil nil #'equal)))
         (when (eq ok :false)
           (setq soloist-panel--last-command-error
                 (or (alist-get "message" event nil nil #'equal)
                     (alist-get "error" event nil nil #'equal)
                     "Player rejected the command")))
         (when (eq ok t)
           (setq soloist-panel--last-command-error nil))
         (soloist-panel--render)))
      ("error"
       (setq soloist-panel--last-command-error
             (or (alist-get "message" event nil nil #'equal)
                 (alist-get "error" event nil nil #'equal)
                 "Player error"))
       (soloist-panel--render))
      ("track_changed"
       ;; Usually followed by playback_state; update the item early if present.
       (when (and soloist-panel--playback (alist-get "item" event))
         (setf (alist-get "item" soloist-panel--playback nil nil #'equal)
               (alist-get "item" event nil nil #'equal))
         (soloist-panel--queue-sync-item-autoplay)
         (soloist-panel--after-track-update)
         (soloist-panel--after-state-change)))
      (_ nil))))

;;; Commands to Soloist

(defun soloist-panel--send-command (command &optional params)
  "Send COMMAND with optional alist PARAMS to Soloist over WebSocket.
Return non-nil when the frame was sent."
  (if (and soloist-panel--ws-process
           (process-live-p soloist-panel--ws-process)
           (eq soloist-panel--connection-state 'open))
      (let ((payload (append (list (cons "type" "command")
                                   (cons "command" command))
                             params)))
        (when soloist-panel--last-command-error
          (setq soloist-panel--last-command-error nil)
          (when (buffer-live-p (soloist-panel--panel-buffer))
            (soloist-panel--render)))
        (soloist-panel--ws-send-frame 1 (json-encode payload))
        t)
    (setq soloist-panel--last-error "No connection to player")
    (soloist-panel--render)
    nil))

(defun soloist-panel--send-play (&optional uri)
  "Send play to Soloist, optionally with URI."
  (soloist-panel--send-command "play"
                               (when uri (list (cons "uri" uri)))))

(defun soloist-panel--send-pause ()
  "Send pause to Soloist."
  (soloist-panel--send-command "pause"))

(defun soloist-panel--send-next ()
  "Send skip_next to Soloist."
  (soloist-panel--send-command "skip_next"))

(defun soloist-panel--send-prev ()
  "Send skip_prev to Soloist."
  (soloist-panel--send-command "skip_prev"))

(defun soloist-panel--send-activate ()
  "Ask Soloist to become the active Connect device."
  (soloist-panel--send-command "activate"))

(defun soloist-panel--send-deactivate ()
  "Ask Soloist to give up active Connect device status."
  (soloist-panel--send-command "deactivate"))

(defun soloist-panel--send-shuffle (enabled)
  "Set shuffle to ENABLED (non-nil means on)."
  (soloist-panel--send-command
   "set_shuffle"
   (list (cons "enabled" (if enabled t json-false)))))

(defun soloist-panel--send-repeat (mode)
  "Set repeat MODE: \"off\", \"context\" or \"track\"."
  (let ((on (list (cons "enabled" t)))
        (off (list (cons "enabled" json-false))))
    (pcase mode
      ("context"
       (soloist-panel--send-command "set_repeat_track" off)
       (soloist-panel--send-command "set_repeat_context" on))
      ("track"
       (soloist-panel--send-command "set_repeat_context" off)
       (soloist-panel--send-command "set_repeat_track" on))
      (_
       (soloist-panel--send-command "set_repeat_track" off)
       (soloist-panel--send-command "set_repeat_context" off)))))

(defun soloist-panel--send-seek-ms (ms)
  "Seek to MS milliseconds, updating the local position optimistically."
  (let* ((dur (soloist-panel--item-duration-ms))
         (ms (max 0 (round ms)))
         (ms (if (> dur 0) (min dur ms) ms)))
    (when (soloist-panel--send-command
           "seek" (list (cons "position_ms" ms)))
      (let ((speed (or (plist-get soloist-panel--position :speed) 0.0)))
        (setq soloist-panel--position
              (list :pos-ms ms
                    :timestamp-ms (soloist-panel--now-ms)
                    :speed speed)))
      (soloist-panel--emit-seeked)
      (soloist-panel--refresh-progress-ui))))

(defun soloist-panel--send-volume (volume)
  "Set Soloist volume to VOLUME (0..100)."
  (let ((v (max 0 (min 100 (round volume)))))
    (when (soloist-panel--send-command
           "set_volume" (list (cons "volume" v)))
      (when soloist-panel--playback
        (setf (alist-get "volume" soloist-panel--playback nil nil #'equal) v))
      (soloist-panel--after-state-change))))

(defun soloist-panel--position-usec ()
  "Return current position in microseconds."
  (* 1000 (soloist-panel--current-position-ms)))

(defun soloist-panel--emit-seeked ()
  "Emit the MPRIS Seeked signal for the current position."
  (when soloist-panel--dbus-registered
    (condition-case err
        (dbus-send-signal :session nil soloist-panel--path
                          soloist-panel--player-interface "Seeked"
                          :int64 (soloist-panel--position-usec))
      (error
       (message "soloist-panel: Seeked signal failed: %s"
                (error-message-string err))))))

;;; Cover art cache

(defun soloist-panel--art-dir ()
  "Return the cover cache directory."
  (expand-file-name "art" soloist-panel-cache-dir))

(defun soloist-panel--cover-file-for-url (url)
  "Return the cache file path for cover URL."
  (expand-file-name (md5 url) (soloist-panel--art-dir)))

(defun soloist-panel--cancel-cover-download ()
  "Stop any running cover download and remove its partial file."
  (let ((proc soloist-panel--cover-process)
        (tmp soloist-panel--cover-tmp))
    (setq soloist-panel--cover-process nil
          soloist-panel--cover-download-url nil
          soloist-panel--cover-tmp nil)
    (when (and proc (process-live-p proc))
      (ignore-errors (delete-process proc)))
    (when (and tmp (file-exists-p tmp))
      (ignore-errors (delete-file tmp)))))

(defun soloist-panel--prune-cover-cache (keep-file)
  "Limit cached cover files to `soloist-panel-cover-cache-max'.
Never delete KEEP-FILE."
  (let ((max soloist-panel-cover-cache-max)
        (dir (soloist-panel--art-dir)))
    (when (and (integerp max) (> max 0) (file-directory-p dir))
      (let* ((files (directory-files dir t "\\`[0-9a-f]+\\'"))
             (excess (- (length files) max)))
        (when (> excess 0)
          (let ((keep (and keep-file (file-truename keep-file)))
                (mtime (lambda (file)
                         (let ((attrs (file-attributes file)))
                           (if attrs
                               (float-time
                                (file-attribute-modification-time attrs))
                             0)))))
            (dolist (file (sort (copy-sequence files)
                                (lambda (a b)
                                  (< (funcall mtime a)
                                     (funcall mtime b)))))
              (when (and (> excess 0)
                         (not (equal (file-truename file) keep)))
                (when (ignore-errors (delete-file file))
                  (setq excess (1- excess)))))))))))

(defun soloist-panel--start-cover-download (url file)
  "Download cover URL into FILE asynchronously."
  (soloist-panel--cancel-cover-download)
  (make-directory (file-name-directory file) t)
  (let ((tmp (concat file ".part")))
    (setq soloist-panel--cover-download-url url
          soloist-panel--cover-tmp tmp)
    (condition-case err
        (setq soloist-panel--cover-process
              (make-process
               :name "soloist-panel-cover"
               :buffer nil
               :noquery t
               :command (list "curl" "-fsSL"
                              "--connect-timeout" "10"
                              "--max-time" "30"
                              "-o" tmp url)
               :sentinel
               (lambda (proc _event)
                 (unless (process-live-p proc)
                   (let ((ok (and (eq (ignore-errors
                                        (process-exit-status proc))
                                      0)
                                  (file-exists-p tmp)
                                  (> (or (file-attribute-size
                                          (file-attributes tmp))
                                         0)
                                     0))))
                     (if (eq proc soloist-panel--cover-process)
                         (progn
                           (setq soloist-panel--cover-process nil
                                 soloist-panel--cover-tmp nil
                                 soloist-panel--cover-download-url nil)
                           (if (and ok
                                    (ignore-errors
                                      (rename-file tmp file t)
                                      t))
                               (progn
                                 (setq soloist-panel--cover-file file
                                       soloist-panel--cover-failed nil)
                                 (soloist-panel--prune-cover-cache file))
                             (ignore-errors (delete-file tmp))
                             (setq soloist-panel--cover-failed t))
                           (soloist-panel--render))
                       ;; Cancelled or stale download: only remove its file.
                       (ignore-errors (delete-file tmp))))
                   (ignore-errors (delete-process proc))))))
      (error
       (soloist-panel--cancel-cover-download)
       (setq soloist-panel--cover-failed t)
       (message "soloist-panel: cover download failed: %s"
                (error-message-string err))))))

(defun soloist-panel--ensure-cover ()
  "Ensure the current track's cover is cached or being downloaded.
Keep the previously displayed cover in place until the next one is
actually available, so switching tracks does not make the panel flicker."
  (if (not soloist-panel--show-cover)
      (progn
        (soloist-panel--cancel-cover-download)
        (soloist-panel--flush-rendered-image)
        (setq soloist-panel--cover-url nil
              soloist-panel--cover-file nil
              soloist-panel--cover-failed nil))
    (let* ((item (soloist-panel--item))
           (url (and item (soloist-panel--cover-url-for-item)))
           (file (and url (soloist-panel--cover-file-for-url url))))
      (cond
       ((null item)
        (soloist-panel--cancel-cover-download)
        (setq soloist-panel--cover-url nil
              soloist-panel--cover-file nil
              soloist-panel--cover-failed nil))
       ((null url)
        ;; The track has no cover metadata; keep the old image until another
        ;; track supplies a cover (or playback stops and clears it above).
        (soloist-panel--cancel-cover-download)
        (setq soloist-panel--cover-url nil
              soloist-panel--cover-failed nil))
       ((not (equal url soloist-panel--cover-url))
        (soloist-panel--cancel-cover-download)
        (setq soloist-panel--cover-url url
              soloist-panel--cover-failed nil)
        (if (file-exists-p file)
            (setq soloist-panel--cover-file file)
          ;; Leave soloist-panel--cover-file untouched: the previous cover
          ;; stays on screen while the new one downloads.
          (soloist-panel--start-cover-download url file)))
       ((and (not (file-exists-p file))
             (not soloist-panel--cover-failed)
             (not (equal url soloist-panel--cover-download-url)))
        (soloist-panel--start-cover-download url file))))))

(defun soloist-panel--mpris-art-url ()
  "Return the MPRIS artUrl: cached file URI if present, else source URL."
  (let* ((url (soloist-panel--cover-url-for-item))
         (file (and url (soloist-panel--cover-file-for-url url))))
    (cond
     ((and file (file-exists-p file))
      (concat "file://" file))
     (url url)
     (t ""))))

;;; State transition hooks

(defun soloist-panel--after-track-update ()
  "React to a change of the current item."
  (soloist-panel--ensure-cover))

(defun soloist-panel--after-state-change ()
  "React to any MPRIS-visible state change."
  (soloist-panel--mpris-notify)
  (soloist-panel--render))

(defun soloist-panel--on-connected ()
  "React to a completed WebSocket connection."
  (setq soloist-panel--last-error nil)
  (when (buffer-live-p (soloist-panel--panel-buffer))
    (soloist-panel--render))
  (soloist-panel--mpris-notify))

(defun soloist-panel--on-disconnect (message-text)
  "React to a lost WebSocket connection with MESSAGE-TEXT."
  (setq soloist-panel--connection-state 'disconnected
        soloist-panel--connected nil
        soloist-panel--last-error message-text)
  (when (buffer-live-p (soloist-panel--panel-buffer))
    (soloist-panel--render))
  (soloist-panel--mpris-notify))

;;; MPRIS service

(defun soloist-panel--vstring (value)
  "Encode VALUE as a D-Bus variant string."
  (list :variant :string (or value "")))

(defun soloist-panel--vbool (value)
  "Encode VALUE as a D-Bus variant boolean."
  (list :variant :boolean (and value t)))

(defun soloist-panel--vdouble (value)
  "Encode VALUE as a D-Bus variant double."
  (list :variant :double (float value)))

(defun soloist-panel--vint64 (value)
  "Encode VALUE as a D-Bus variant int64."
  (list :variant :int64 (round value)))

(defun soloist-panel--vobject-path (value)
  "Encode VALUE as a D-Bus variant object path."
  (list :variant :object-path value))

(defun soloist-panel--mpris-playback-status ()
  "Return MPRIS PlaybackStatus."
  (cond
   ((not soloist-panel--connected) "Stopped")
   ((equal (soloist-panel--status) "playing") "Playing")
   ((equal (soloist-panel--status) "paused") "Paused")
   ((equal (soloist-panel--status) "buffering") "Playing")
   (t "Stopped")))

(defun soloist-panel--mpris-loop-status ()
  "Return MPRIS LoopStatus."
  (pcase (soloist-panel--repeat)
    ("context" "Playlist")
    ("track" "Track")
    (_ "None")))

(defun soloist-panel--mpris-metadata ()
  "Return the MPRIS Metadata dictionary as a D-Bus a{sv} value."
  (let ((item (soloist-panel--item)))
    (if (null item)
        (cons :array
              (list (list :dict-entry "mpris:trackid"
                          (soloist-panel--vobject-path
                           "/org/mpris/MediaPlayer2/TrackList/NoTrack"))))
      (let ((entries nil)
            (duration (soloist-panel--item-duration-ms))
            (artists (soloist-panel--item-artists))
            (album (soloist-panel--item-album))
            (uri (soloist-panel--item-uri))
            (art (soloist-panel--mpris-art-url)))
        (push (list :dict-entry "mpris:trackid"
                    (soloist-panel--vobject-path (soloist-panel--track-id)))
              entries)
        (when (> duration 0)
          (push (list :dict-entry "mpris:length"
                      (soloist-panel--vint64 (* duration 1000)))
                entries))
        (push (list :dict-entry "xesam:title"
                    (soloist-panel--vstring (soloist-panel--item-title)))
              entries)
        (when artists
          (push (list :dict-entry "xesam:artist"
                      (list :variant (cons :array artists)))
                entries))
        (when (and (stringp album) (not (string-empty-p album)))
          (push (list :dict-entry "xesam:album"
                      (soloist-panel--vstring album))
                entries))
        (when (and (stringp uri) (not (string-empty-p uri)))
          (push (list :dict-entry "xesam:url"
                      (soloist-panel--vstring uri))
                entries))
        (when (and (stringp art) (not (string-empty-p art)))
          (push (list :dict-entry "mpris:artUrl"
                      (soloist-panel--vstring art))
                entries))
        (append (list :array) (nreverse entries))))))

(defun soloist-panel--player-props ()
  "Return all MPRIS Player properties as an alist of (NAME . VARIANT)."
  (list
   (cons "PlaybackStatus"
         (soloist-panel--vstring (soloist-panel--mpris-playback-status)))
   (cons "LoopStatus"
         (soloist-panel--vstring (soloist-panel--mpris-loop-status)))
   (cons "Rate" (soloist-panel--vdouble 1.0))
   (cons "Shuffle" (soloist-panel--vbool (soloist-panel--shuffle-p)))
   (cons "Metadata" (list :variant (soloist-panel--mpris-metadata)))
   (cons "Volume" (soloist-panel--vdouble (/ (soloist-panel--volume) 100.0)))
   (cons "Position" (soloist-panel--vint64 (soloist-panel--position-usec)))
   (cons "MinimumRate" (soloist-panel--vdouble 1.0))
   (cons "MaximumRate" (soloist-panel--vdouble 1.0))
   (cons "CanGoNext" (soloist-panel--vbool t))
   (cons "CanGoPrevious" (soloist-panel--vbool t))
   (cons "CanPlay" (soloist-panel--vbool t))
   (cons "CanPause" (soloist-panel--vbool t))
   (cons "CanSeek" (soloist-panel--vbool t))
   (cons "CanControl" (soloist-panel--vbool t))))

(defun soloist-panel--root-props ()
  "Return all MPRIS root properties as an alist of (NAME . VARIANT)."
  (list
   (cons "CanQuit" (soloist-panel--vbool nil))
   (cons "Fullscreen" (soloist-panel--vbool nil))
   (cons "CanSetFullscreen" (soloist-panel--vbool nil))
   (cons "CanRaise" (soloist-panel--vbool t))
   (cons "HasTrackList" (soloist-panel--vbool nil))
   (cons "Identity" (soloist-panel--vstring soloist-panel--player-name))
   (cons "DesktopEntry" (soloist-panel--vstring "spotify"))
   (cons "SupportedUriSchemes"
         (list :variant (list :array "spotify")))
   (cons "SupportedMimeTypes"
         (list :variant (list :array "audio/mpeg" "audio/ogg" "audio/flac")))))

(defun soloist-panel--props-dict (props)
  "Encode PROPS alist as a D-Bus a{sv}."
  (cons :array
        (mapcar (lambda (entry)
                  (list :dict-entry (car entry) (cdr entry)))
                props)))

(defun soloist-panel--dbus-get (interface property)
  "Handle org.freedesktop.DBus.Properties.Get."
  (cond
   ((or (equal interface soloist-panel--player-interface)
        (equal interface soloist-panel--root-interface))
    (let* ((props (if (equal interface soloist-panel--player-interface)
                      (soloist-panel--player-props)
                    (soloist-panel--root-props)))
           (pair (assoc property props)))
      (if pair
          (list (cdr pair))
        (list :error "org.freedesktop.DBus.Error.UnknownProperty"
              (format "Unknown property %s on %s" property interface)))))
   (t
    (list :error "org.freedesktop.DBus.Error.UnknownInterface"
          (format "Unknown interface %s" interface)))))

(defun soloist-panel--dbus-get-all (interface)
  "Handle org.freedesktop.DBus.Properties.GetAll."
  (cond
   ((equal interface soloist-panel--player-interface)
    (list (soloist-panel--props-dict (soloist-panel--player-props))))
   ((equal interface soloist-panel--root-interface)
    (list (soloist-panel--props-dict (soloist-panel--root-props))))
   (t
    (list :error "org.freedesktop.DBus.Error.UnknownInterface"
          (format "Unknown interface %s" interface)))))

(defun soloist-panel--dbus-unbox (value)
  "Unbox a D-Bus variant value.
Emacs represents incoming D-Bus variants as one-element lists (for
example a variant double 0.7 arrives as (0.7), a boolean as (t) or
(nil)).  Keyword-tagged wrappers are also accepted."
  (cond
   ((and (consp value) (null (cdr value)))
    (car value))
   ((and (consp value)
         (memq (car value) '(:variant :string :double :boolean :int64 :object-path)))
    (let ((inner (cdr value)))
      (cond
       ((and (consp inner) (null (cdr inner))) (car inner))
       ((and (consp inner) (keywordp (car inner)) (null (cddr inner)))
        (cadr inner))
       (t inner))))
   (t value)))

(defun soloist-panel--dbus-set (interface property value)
  "Handle org.freedesktop.DBus.Properties.Set."
  (let ((value (soloist-panel--dbus-unbox value)))
    (cond
     ((equal interface soloist-panel--player-interface)
      (pcase property
        ("Volume"
         (if (numberp value)
             (progn (soloist-panel--send-volume (* value 100.0)) :ignore)
           (list :error "org.freedesktop.DBus.Error.InvalidArgs"
                 "Volume must be a double")))
        ("Shuffle"
         (soloist-panel--send-shuffle (soloist-panel--json-true-p value))
         :ignore)
        ("LoopStatus"
         (pcase value
           ("None" (soloist-panel--send-repeat "off") :ignore)
           ("Playlist" (soloist-panel--send-repeat "context") :ignore)
           ("Track" (soloist-panel--send-repeat "track") :ignore)
           (_ (list :error "org.freedesktop.DBus.Error.InvalidArgs"
                    "LoopStatus must be None, Playlist or Track"))))
        ((or "PlaybackStatus" "Rate" "Metadata" "Position"
             "MinimumRate" "MaximumRate" "CanGoNext" "CanGoPrevious"
             "CanPlay" "CanPause" "CanSeek" "CanControl")
         (list :error "org.freedesktop.DBus.Error.PropertyReadOnly"
               (format "Property %s is read-only" property)))
        (_
         (list :error "org.freedesktop.DBus.Error.UnknownProperty"
               (format "Unknown property %s" property)))))
     ((equal interface soloist-panel--root-interface)
      (list :error "org.freedesktop.DBus.Error.PropertyReadOnly"
            (format "Property %s is read-only" property)))
     (t
      (list :error "org.freedesktop.DBus.Error.UnknownInterface"
            (format "Unknown interface %s" interface))))))

(defun soloist-panel--mpris-notify ()
  "Emit PropertiesChanged if MPRIS-visible properties have changed."
  (when soloist-panel--dbus-registered
    (let* ((all (soloist-panel--player-props))
           (new (cl-remove-if (lambda (entry) (equal (car entry) "Position"))
                              all))
           (old soloist-panel--last-mpris-props)
           (changed
            (cl-loop for (key . value) in new
                     unless (equal value (cdr (assoc key old)))
                     collect (list :dict-entry key value))))
      (setq soloist-panel--last-mpris-props new)
      (when changed
        (condition-case err
            (dbus-send-signal :session nil soloist-panel--path
                              soloist-panel--properties-interface
                              "PropertiesChanged"
                              :string soloist-panel--player-interface
                              (cons :array changed)
                              (list :array))
          (error
           (message "soloist-panel: PropertiesChanged failed: %s"
                    (error-message-string err))))))))

(defun soloist-panel--mpris-raise ()
  "Handle org.mpris.MediaPlayer2.Raise."
  (soloist-panel-show)
  :ignore)

(defun soloist-panel--mpris-quit ()
  "Handle org.mpris.MediaPlayer2.Quit."
  (list :error "org.freedesktop.DBus.Error.NotSupported"
        "Player is managed outside MPRIS"))

(defun soloist-panel--mpris-play ()
  "Handle Player.Play."
  (soloist-panel--send-play)
  :ignore)

(defun soloist-panel--mpris-pause ()
  "Handle Player.Pause."
  (soloist-panel--send-pause)
  :ignore)

(defun soloist-panel--mpris-play-pause ()
  "Handle Player.PlayPause."
  (if (soloist-panel--playing-p)
      (soloist-panel--send-pause)
    (soloist-panel--send-play))
  :ignore)

(defun soloist-panel--mpris-stop ()
  "Handle Player.Stop (mapped to pause)."
  (soloist-panel--send-pause)
  :ignore)

(defun soloist-panel--mpris-next ()
  "Handle Player.Next."
  (soloist-panel--send-next)
  :ignore)

(defun soloist-panel--mpris-previous ()
  "Handle Player.Previous."
  (soloist-panel--send-prev)
  :ignore)

(defun soloist-panel--mpris-seek (offset)
  "Handle Player.Seek by OFFSET microseconds."
  (let ((target (+ (soloist-panel--position-usec) offset)))
    (soloist-panel--send-seek-ms (/ (max 0 target) 1000.0)))
  :ignore)

(defun soloist-panel--mpris-set-position (track-id position)
  "Handle Player.SetPosition for TRACK-ID to POSITION microseconds."
  (if (equal track-id (soloist-panel--track-id))
      (progn
        (soloist-panel--send-seek-ms (/ (max 0 position) 1000.0))
        :ignore)
    (list :error "org.freedesktop.DBus.Error.InvalidArgs"
          "TrackId does not match the current track")))

(defun soloist-panel--mpris-open-uri (uri)
  "Handle Player.OpenUri for URI."
  (if (and (stringp uri) (string-match-p "\\`spotify:" uri))
      (progn (soloist-panel--send-play uri) :ignore)
    (list :error "org.freedesktop.DBus.Error.NotSupported"
          "Only spotify: URIs are supported")))

(defvar soloist-panel--introspection-xml)

(defun soloist-panel--mpris-introspect ()
  "Handle org.freedesktop.DBus.Introspectable.Introspect."
  (list soloist-panel--introspection-xml))

(defun soloist-panel--mpris-ping ()
  "Handle org.freedesktop.DBus.Peer.Ping."
  :ignore)

(defconst soloist-panel--introspection-xml
  (mapconcat #'identity
             '("<!DOCTYPE node PUBLIC '-//freedesktop//DTD D-BUS Object Introspection 1.0//EN'"
               " 'http://www.freedesktop.org/standards/dbus/1.0/introspect.dtd'>"
               "<node>"
               "  <interface name='org.mpris.MediaPlayer2'>"
               "    <method name='Raise'/>"
               "    <method name='Quit'/>"
               "    <property name='CanQuit' type='b' access='read'/>"
               "    <property name='Fullscreen' type='b' access='read'/>"
               "    <property name='CanSetFullscreen' type='b' access='read'/>"
               "    <property name='CanRaise' type='b' access='read'/>"
               "    <property name='HasTrackList' type='b' access='read'/>"
               "    <property name='Identity' type='s' access='read'/>"
               "    <property name='DesktopEntry' type='s' access='read'/>"
               "    <property name='SupportedUriSchemes' type='as' access='read'/>"
               "    <property name='SupportedMimeTypes' type='as' access='read'/>"
               "  </interface>"
               "  <interface name='org.mpris.MediaPlayer2.Player'>"
               "    <method name='Next'/>"
               "    <method name='Previous'/>"
               "    <method name='Pause'/>"
               "    <method name='PlayPause'/>"
               "    <method name='Stop'/>"
               "    <method name='Play'/>"
               "    <method name='Seek'>"
               "      <arg name='Offset' type='x' direction='in'/>"
               "    </method>"
               "    <method name='SetPosition'>"
               "      <arg name='TrackId' type='o' direction='in'/>"
               "      <arg name='Position' type='x' direction='in'/>"
               "    </method>"
               "    <method name='OpenUri'>"
               "      <arg name='Uri' type='s' direction='in'/>"
               "    </method>"
               "    <signal name='Seeked'>"
               "      <arg name='Position' type='x'/>"
               "    </signal>"
               "    <property name='PlaybackStatus' type='s' access='read'/>"
               "    <property name='LoopStatus' type='s' access='readwrite'/>"
               "    <property name='Rate' type='d' access='readwrite'/>"
               "    <property name='Shuffle' type='b' access='readwrite'/>"
               "    <property name='Metadata' type='a{sv}' access='read'/>"
               "    <property name='Volume' type='d' access='readwrite'/>"
               "    <property name='Position' type='x' access='read'/>"
               "    <property name='MinimumRate' type='d' access='read'/>"
               "    <property name='MaximumRate' type='d' access='read'/>"
               "    <property name='CanGoNext' type='b' access='read'/>"
               "    <property name='CanGoPrevious' type='b' access='read'/>"
               "    <property name='CanPlay' type='b' access='read'/>"
               "    <property name='CanPause' type='b' access='read'/>"
               "    <property name='CanSeek' type='b' access='read'/>"
               "    <property name='CanControl' type='b' access='read'/>"
               "  </interface>"
               "  <interface name='org.freedesktop.DBus.Properties'>"
               "    <method name='Get'>"
               "      <arg name='interface_name' type='s' direction='in'/>"
               "      <arg name='property_name' type='s' direction='in'/>"
               "      <arg name='value' type='v' direction='out'/>"
               "    </method>"
               "    <method name='GetAll'>"
               "      <arg name='interface_name' type='s' direction='in'/>"
               "      <arg name='props' type='a{sv}' direction='out'/>"
               "    </method>"
               "    <method name='Set'>"
               "      <arg name='interface_name' type='s' direction='in'/>"
               "      <arg name='property_name' type='s' direction='in'/>"
               "      <arg name='value' type='v' direction='in'/>"
               "    </method>"
               "    <signal name='PropertiesChanged'>"
               "      <arg name='interface_name' type='s'/>"
               "      <arg name='changed_properties' type='a{sv}'/>"
               "      <arg name='invalidated_properties' type='as'/>"
               "    </signal>"
               "  </interface>"
               "  <interface name='org.freedesktop.DBus.Introspectable'>"
               "    <method name='Introspect'>"
               "      <arg name='xml_data' type='s' direction='out'/>"
               "    </method>"
               "  </interface>"
               "</node>")
             "\n")
  "D-Bus introspection XML for the MPRIS object.")

(defun soloist-panel--register-mpris ()
  "Register the MPRIS service and all its methods on the session bus."
  (unless soloist-panel--dbus-registered
    (setq soloist-panel--last-mpris-props nil)
    (let ((objs nil))
      (cl-labels
          ((reg (interface method handler)
                (push (dbus-register-method
                       :session soloist-panel--service soloist-panel--path
                       interface method handler t)
                      objs)))
        (condition-case err
            (progn
              (reg soloist-panel--root-interface "Raise"
                   #'soloist-panel--mpris-raise)
              (reg soloist-panel--root-interface "Quit"
                   #'soloist-panel--mpris-quit)
              (reg soloist-panel--player-interface "Next"
                   #'soloist-panel--mpris-next)
              (reg soloist-panel--player-interface "Previous"
                   #'soloist-panel--mpris-previous)
              (reg soloist-panel--player-interface "Pause"
                   #'soloist-panel--mpris-pause)
              (reg soloist-panel--player-interface "PlayPause"
                   #'soloist-panel--mpris-play-pause)
              (reg soloist-panel--player-interface "Stop"
                   #'soloist-panel--mpris-stop)
              (reg soloist-panel--player-interface "Play"
                   #'soloist-panel--mpris-play)
              (reg soloist-panel--player-interface "Seek"
                   #'soloist-panel--mpris-seek)
              (reg soloist-panel--player-interface "SetPosition"
                   #'soloist-panel--mpris-set-position)
              (reg soloist-panel--player-interface "OpenUri"
                   #'soloist-panel--mpris-open-uri)
              (reg soloist-panel--properties-interface "Get"
                   #'soloist-panel--dbus-get)
              (reg soloist-panel--properties-interface "GetAll"
                   #'soloist-panel--dbus-get-all)
              (reg soloist-panel--properties-interface "Set"
                   #'soloist-panel--dbus-set)
              (reg soloist-panel--introspect-interface "Introspect"
                   #'soloist-panel--mpris-introspect)
              (reg soloist-panel--peer-interface "Ping"
                   #'soloist-panel--mpris-ping)
              (setq soloist-panel--dbus-objects (nreverse objs))
              (dbus-register-service :session soloist-panel--service)
              (setq soloist-panel--dbus-registered t))
          (error
           (dolist (obj objs)
             (ignore-errors (dbus-unregister-object obj)))
           (setq soloist-panel--dbus-objects nil)
           (message "soloist-panel: MPRIS registration failed: %s"
                    (error-message-string err))))))))

(defun soloist-panel--unregister-mpris ()
  "Unregister the MPRIS service."
  (when soloist-panel--dbus-registered
    (dolist (obj soloist-panel--dbus-objects)
      (ignore-errors (dbus-unregister-object obj)))
    (ignore-errors (dbus-unregister-service :session soloist-panel--service))
    (setq soloist-panel--dbus-objects nil
          soloist-panel--dbus-registered nil
          soloist-panel--last-mpris-props nil)))

;;; Faces

(defface soloist-panel-track-title
  '((t (:weight bold :height 1.65)))
  "Face for the track title.")

(defface soloist-panel-track-artist
  '((t (:weight normal :slant italic :height 1.15 :foreground "#b3b3b3")))
  "Face for track artists.")

(defface soloist-panel-context
  '((t (:inherit shadow :height 0.78)))
  "Face for the small context line at the top.")

(defface soloist-panel-control
  '((t (:weight bold :height 1.35)))
  "Face for the visual transport controls.")

(defface soloist-panel-volume
  '((t (:weight semi-bold)))
  "Face for the speaker icon and volume percentage.")

(defface soloist-panel-mode-on
  '((t (:foreground "#1db954" :weight semi-bold)))
  "Face for enabled playback modes.")

(defface soloist-panel-mode-off
  '((t (:inherit shadow)))
  "Face for disabled playback modes.")

(defface soloist-panel-album
  '((t (:slant italic :inherit shadow)))
  "Face for the album name.")

(defface soloist-panel-muted
  '((t (:inherit shadow)))
  "Face for secondary information.")

(defface soloist-panel-playing
  '((t (:foreground "#1db954" :weight bold)))
  "Face for the playing status.")

(defface soloist-panel-paused
  '((t (:foreground "#e0a800" :weight bold)))
  "Face for the paused status.")

(defface soloist-panel-stopped
  '((t (:foreground "#999999" :weight bold)))
  "Face for the stopped/offline status.")

(defface soloist-panel-error
  '((t (:foreground "#ff5f5f" :weight semi-bold)))
  "Face for error messages.")

(defface soloist-panel-progress-played
  '((t (:foreground "#1db954")))
  "Face for the played part of the progress bar.")

(defface soloist-panel-progress-remaining
  '((t (:foreground "#555555")))
  "Face for the unplayed part of the progress bar.")

(defface soloist-panel-volume-on
  '((t (:foreground "#1db954")))
  "Face for filled volume blocks.")

(defface soloist-panel-volume-off
  '((t (:foreground "#555555")))
  "Face for empty volume blocks.")

(defface soloist-panel-cover-only-glyph
  '((t (:height 8.0 :foreground "#666666")))
  "Face for the large placeholder glyph in cover-only mode.")

(defface soloist-panel-queue-header
  '((t (:weight bold :foreground "#1db954")))
  "Face for the queue heading.")

(defface soloist-panel-queue-track
  '((t (:weight semi-bold)))
  "Face for upcoming track titles.")

(defface soloist-panel-hint-group
  '((t (:weight bold :inherit shadow)))
  "Face for the group labels in the key hint footer.")

(defface soloist-panel-key
  '((t (:weight bold)))
  "Face for key names and editable values in menus.")

;;; Panel buffer rendering

(defvar soloist-panel--bar-start nil)
(defvar soloist-panel--bar-end nil)
(defvar soloist-panel--status-start nil)
(defvar soloist-panel--status-end nil)
(make-variable-buffer-local 'soloist-panel--bar-start)
(make-variable-buffer-local 'soloist-panel--bar-end)
(make-variable-buffer-local 'soloist-panel--status-start)
(make-variable-buffer-local 'soloist-panel--status-end)

(defvar soloist-panel--rendered-width nil
  "Last layout signature used for the panel window.")

(defun soloist-panel--format-time (ms)
  "Format MS milliseconds as m:ss or h:mm:ss."
  (let* ((seconds (max 0 (floor ms 1000)))
         (hours (/ seconds 3600))
         (minutes (/ (% seconds 3600) 60))
         (secs (% seconds 60)))
    (if (> hours 0)
        (format "%d:%02d:%02d" hours minutes secs)
      (format "%d:%02d" minutes secs))))

(defun soloist-panel--layout ()
  "Return (WINDOW BODY-PX BODY-COLS GRAPHIC-P) for the panel window."
  (let* ((win (or (get-buffer-window (current-buffer) t)
                  (selected-window)))
         (graphic (and (display-graphic-p (window-frame win)) t))
         (body-px (and graphic (fboundp 'window-body-width)
                       (window-body-width win t)))
         (body-cols (window-body-width win)))
    (list win body-px body-cols graphic)))

(defun soloist-panel--layout-signature (win)
  "Return a value that changes when WIN needs a full redraw."
  (let ((graphic (display-graphic-p (window-frame win))))
    (if (and soloist-panel--cover-only soloist-panel--show-cover)
        (if graphic
            (list :cover (window-body-width win t) (window-body-height win t))
          (list :cover (window-body-width win) (window-body-height win)))
      (if graphic
          (list :panel (window-body-width win t)
                (window-body-height win t))
        (list :panel (window-body-width win) (window-body-height win))))))

(defun soloist-panel--problems ()
  "Return current human-readable problem messages."
  (let (problems)
    (when (and soloist-panel--last-error
               (not (string-empty-p soloist-panel--last-error)))
      (push soloist-panel--last-error problems))
    (when (and soloist-panel--last-command-error
               (not (string-empty-p soloist-panel--last-command-error)))
      (push (concat "Command: " soloist-panel--last-command-error) problems))
    (nreverse problems)))

(defun soloist-panel--hint-item (keys label)
  "Return one hint fragment pairing KEYS with LABEL."
  (concat (propertize keys 'face 'soloist-panel-key)
          (propertize (concat " " label) 'face 'soloist-panel-muted)))

(defun soloist-panel--hint-line (group fragments)
  "Return one hint line for GROUP built from FRAGMENTS."
  (concat
   (propertize (format "%-10s " group)
               'face 'soloist-panel-hint-group)
   (mapconcat #'identity fragments
              (propertize " · " 'face 'soloist-panel-muted))))

(defun soloist-panel--hint-lines ()
  "Return the current key hint lines for the panel footer."
  (let* ((key (lambda (id)
                (or (soloist-panel--effective-key id) "?")))
         (pair (lambda (a b)
                 (format "%s/%s" (funcall key a) (funcall key b)))))
    (append
     (list
      (soloist-panel--hint-line
       "Playback"
       (list (soloist-panel--hint-item (funcall key 'toggle) "play/pause")
             (soloist-panel--hint-item
              (funcall pair 'next 'previous) "next/prev")
             (soloist-panel--hint-item
              (funcall pair 'seek-forward 'seek-backward) "seek 5s")
             (soloist-panel--hint-item
              (funcall pair 'seek-backward-15 'seek-forward-15) "seek 15s")))
      (soloist-panel--hint-line
       "Sound"
       (list (soloist-panel--hint-item
              (funcall pair 'volume-up 'volume-down) "volume")
             (soloist-panel--hint-item (funcall key 'shuffle) "shuffle")
             (soloist-panel--hint-item (funcall key 'repeat) "repeat")))
      (soloist-panel--hint-line
       "Device"
       (list (soloist-panel--hint-item
              (funcall key 'activate) "activate Soloist")
             (soloist-panel--hint-item
              (funcall key 'deactivate) "deactivate Soloist")))
      (soloist-panel--hint-line
       "View"
       (append
        (when soloist-panel--show-cover
          (list (soloist-panel--hint-item
                 (funcall key 'cover-only) "cover-only")))
        (list (soloist-panel--hint-item (funcall key 'queue) "queue")
              (soloist-panel--hint-item (funcall key 'hints) "hints")
              (soloist-panel--hint-item (funcall key 'settings) "settings")
              (soloist-panel--hint-item (funcall key 'quit) "hide")))))
     (list
      (soloist-panel--hint-line
       "Connection"
       (append
        (list (soloist-panel--hint-item
               (funcall key 'reconnect) "reconnect"))
        (when soloist-panel--auto-start
          (list (soloist-panel--hint-item
                 (funcall key 'restart) "restart with WebSocket")))))))))

(defun soloist-panel--insert-hint-block ()
  "Insert the hint footer as one left-aligned, centered block."
  (let* ((lines (soloist-panel--hint-lines))
         (graphic (nth 3 (soloist-panel--layout)))
         (widths (mapcar (lambda (line)
                           (soloist-panel--text-measure line graphic))
                         lines))
         (max-px (apply #'max 0 (mapcar #'car widths)))
         (max-cols (apply #'max 0 (mapcar #'cdr widths))))
    (dolist (line lines)
      (soloist-panel--insert-indent max-px max-cols)
      (insert line)
      (insert "\n"))))

(defun soloist-panel--panel-text-lines ()
  "Return the number of non-cover text lines in the normal panel.
The title/artist block and the five-row queue block keep their full
height even while data is missing, so their contents changing never
resizes the cover."
  (let ((lines 9)
        (problems (soloist-panel--problems)))
    (when (nth 3 (soloist-panel--layout))
      (setq lines (1+ lines)))
    (setq lines (+ lines 2))
    (when problems
      (setq lines (+ lines 1 (length problems))))
    (when (and soloist-panel--show-queue
               (not soloist-panel--cover-only))
      ;; A blank separator, the heading, and the fixed five queue rows.
      (setq lines (+ lines 2 soloist-panel--queue-size)))
    (when soloist-panel--show-hints
      (setq lines (+ lines (length (soloist-panel--hint-lines)))))
    lines))

(defun soloist-panel--panel-cover-size (win)
  "Return the responsive cover size in pixels for the normal panel in WIN."
  (when (and win (display-graphic-p (window-frame win))
             (fboundp 'window-body-height))
    (let* ((w (window-body-width win t))
           (h (window-body-height win t)))
      (when (and w h (> w 0) (> h 0))
        (let* ((line-h (+ (max 1 (frame-char-height)) 1))
               ;; Reserve room only for the lines actually rendered, so
               ;; hiding hints or messages lets the cover grow into the space.
               (reserved (* (soloist-panel--panel-text-lines) line-h))
               (margin (max 8 (round (* h 0.025))))
               (by-height (- h reserved (* 2 margin)))
               (by-width (round (* w 0.55))))
          (max 32 (min by-height by-width)))))))

(defun soloist-panel--insert-indent (content-px content-cols)
  "Insert indentation that centers CONTENT-PX/CONTENT-COLS in the window."
  (pcase-let ((`(,_win ,body-px ,body-cols ,graphic) (soloist-panel--layout)))
    (if (and graphic body-px (> body-px 0))
        (let ((indent (max 0 (/ (- body-px content-px) 2))))
          (when (> indent 0)
            ;; A one-element list means pixels for `space :width'.
            (insert (propertize " " 'display
                                (list 'space :width (list indent))))))
      (let ((indent (max 0 (/ (- (or body-cols 0) content-cols) 2))))
        (when (> indent 0)
          (insert (make-string indent ?\s)))))))

(defun soloist-panel--text-measure (text graphic)
  "Return (PIXELS . COLUMNS) for propertized TEXT."
  (cons (if (and graphic (fboundp 'string-pixel-width))
            (string-pixel-width text)
          0)
        (string-width (substring-no-properties text))))

(defun soloist-panel--insert-centered (text &optional face)
  "Insert TEXT centered on its own line, optionally with FACE."
  (pcase-let ((`(,_win ,_body-px ,_body-cols ,graphic) (soloist-panel--layout)))
    (let* ((display-text (if face (propertize text 'face face) text))
           (measure (soloist-panel--text-measure display-text graphic)))
      (soloist-panel--insert-indent (car measure) (cdr measure))
      (insert display-text)
      (insert "\n"))))

(defun soloist-panel--status-info ()
  "Return (LABEL . FACE) for the current connection/playback state."
  (cond
   ((not soloist-panel--connected)
    (cons "○ Offline" 'soloist-panel-stopped))
   ((equal (soloist-panel--status) "playing")
    (cons "● Playing" 'soloist-panel-playing))
   ((equal (soloist-panel--status) "paused")
    (cons "⏸ Paused" 'soloist-panel-paused))
   ((equal (soloist-panel--status) "buffering")
    (cons "⋯ Buffering" 'soloist-panel-playing))
   ((equal (soloist-panel--status) "idle")
    (cons "■ Stopped" 'soloist-panel-stopped))
   (t
    (cons (format "● %s" (soloist-panel--status)) 'soloist-panel-stopped))))

(defun soloist-panel--context-type-label (type)
  "Return an English label for context entity TYPE."
  (pcase type
    ("playlist" "Playlist")
    ("album" "Album")
    ("artist" "Artist")
    ("show" "Podcast")
    ("collection" "Collection")
    ("audiobook" "Audiobook")
    ("station" "Station")
    ((or 'nil "") "Context")
    (_ (capitalize (or type "Context")))))

(defun soloist-panel--context-line ()
  "Return the context description without a source label."
  (let ((name (soloist-panel--context-name))
        (type (soloist-panel--context-type))
        (artist-id (soloist-panel--context-artist-id)))
    (cond
     (soloist-panel--autoplay-p
      "Recommendations")
     (artist-id
      (let ((artist-name (soloist-panel--context-artist-name artist-id)))
        (if (and (stringp artist-name) (not (string-empty-p artist-name)))
            (format "Artist · %s" artist-name)
          "Artist")))
     ((soloist-panel--recommendations-context-p)
      "Recommendations")
     ((and (stringp name) (not (string-empty-p name)))
      (format "%s · %s"
              (soloist-panel--context-type-label type) name))
     (t
      "No context"))))

(defun soloist-panel--repeat-label ()
  "Return the English repeat mode label."
  (pcase (soloist-panel--repeat)
    ("context" "context")
    ("track" "track")
    (_ "off")))

(defun soloist-panel--make-cover-image (file size)
  "Return a cover image from FILE displayed as SIZE x SIZE pixels, or nil."
  (when (and (stringp file) (file-exists-p file)
             (integerp size) (> size 0))
    (let ((type (ignore-errors (image-type-from-file-header file))))
      (when type
        (ignore-errors
          ;; :scale 1.0 keeps the requested pixel size so centering is exact
          ;; even when Emacs uses a non-unit image scaling factor.
          (create-image file type nil
                        :width size :height size
                        :scale 1.0
                        :ascent 'center))))))

(defun soloist-panel--flush-rendered-image ()
  "Release the cover image cached by the panel, if there is one."
  (when soloist-panel--rendered-image
    (ignore-errors (image-flush soloist-panel--rendered-image t)))
  (setq soloist-panel--rendered-image nil
        soloist-panel--rendered-image-file nil
        soloist-panel--rendered-image-size nil))

(defun soloist-panel--get-cover-image (file size)
  "Return a cover image for FILE at SIZE pixels, or nil.
Reuses the current image when FILE and SIZE are unchanged, and flushes
the previous image from Emacs' image cache as soon as it is replaced."
  (if (and (stringp file) (file-exists-p file)
           (integerp size) (> size 0))
      (if (and soloist-panel--rendered-image
               (equal file soloist-panel--rendered-image-file)
               (eql size soloist-panel--rendered-image-size))
          soloist-panel--rendered-image
        (soloist-panel--flush-rendered-image)
        (let ((image (soloist-panel--make-cover-image file size)))
          (when image
            (setq soloist-panel--rendered-image image
                  soloist-panel--rendered-image-file file
                  soloist-panel--rendered-image-size size))
          image))
    (soloist-panel--flush-rendered-image)
    nil))

(defun soloist-panel--terminal-cover-metrics (win)
  "Return (COLS . ROWS) reserved for the cover area in terminal WIN."
  (let* ((cols (max 1 (window-body-width win)))
         (rows (max 1 (window-body-height win)))
         (text-lines (max 0 (soloist-panel--panel-text-lines)))
         (available (max 1 (- rows text-lines)))
         (max-by-width (max 2 (floor (* cols 0.275))))
         (cover-rows (max 1 (min available max-by-width)))
         (cover-cols (max 6 (min cols (* 2 cover-rows)))))
    (cons cover-cols cover-rows)))

(defun soloist-panel--insert-blank-cover-box (target)
  "Insert a centered TARGET-pixel blank square for a pending cover."
  (let* ((char-w (max 1 (frame-char-width)))
         (cols (max 1 (/ target char-w))))
    (soloist-panel--insert-indent target cols)
    (insert (propertize " " 'display
                        (list 'space
                              :width (list target)
                              :height (list target))))
    (insert "\n")))

(defun soloist-panel--insert-cover ()
  "Insert the centered cover image, or a fixed-size empty placeholder.
The placeholder occupies the same space as a loaded cover, both on
graphical displays and in text terminals."
  (let* ((layout (soloist-panel--layout))
         (win (nth 0 layout))
         (graphic (nth 3 layout))
         (target (if graphic
                     (or (soloist-panel--panel-cover-size win)
                         soloist-panel-cover-size)
                   nil))
         (image (and graphic
                     (soloist-panel--get-cover-image
                      soloist-panel--cover-file target))))
    (cond
     ((not graphic)
      ;; Text terminals cannot show the image; reserve a fixed block of
      ;; lines with square proportions in every state.
      (soloist-panel--flush-rendered-image)
      (let* ((metrics (soloist-panel--terminal-cover-metrics win))
             (rows (max 1 (cdr metrics)))
             (above (/ (- rows 1) 2))
             (below (- rows 1 above)))
        (dotimes (_ above) (insert "\n"))
        (soloist-panel--insert-centered "♪" 'soloist-panel-muted)
        (dotimes (_ below) (insert "\n"))))
     (image
      (let* ((dims (image-size image t))
             (width (if dims (car dims) target)))
        (soloist-panel--insert-indent width
                                      (max 1 (/ width (frame-char-width))))
        (insert-image image)
        (insert "\n")))
     (target
      ;; No cover yet (or none available): reserve exactly the same square
      ;; as a real image so nothing below moves when the image arrives.
      (soloist-panel--insert-blank-cover-box target))
     (t
      (insert "\n")))))

(defun soloist-panel--cover-only-size (win)
  "Return the pixel size for the cover-only image in WIN, or nil."
  (when (display-graphic-p (window-frame win))
    (let ((w (window-body-width win t))
          (h (window-body-height win t)))
      (when (and w h (> w 0) (> h 0))
        (let* ((dim (min w h))
               (pad (max 8 (round (* dim 0.02)))))
          (max 64 (- dim (* 2 pad))))))))

(defun soloist-panel--insert-cover-only ()
  "Insert a single large cover centered in the panel window."
  (pcase-let ((`(,win ,body-px ,_body-cols ,graphic)
               (soloist-panel--layout)))
    (if (not graphic)
        (progn
          (soloist-panel--flush-rendered-image)
          (let* ((height (window-body-height win))
                 (top (max 0 (/ (- height 1) 2))))
            (insert (make-string top ?\n))
            (soloist-panel--insert-centered "♪" 'soloist-panel-cover-only-glyph)))
      (let* ((body-h (window-body-height win t))
             (target (soloist-panel--cover-only-size win))
             (image (and target
                         (soloist-panel--get-cover-image
                          soloist-panel--cover-file target))))
        (if image
            (let* ((dims (image-size image t))
                   (w (if dims (car dims) target))
                   (h (if dims (cdr dims) target))
                   (left (max 0 (/ (- body-px w) 2)))
                   (top (max 0 (/ (- body-h h) 2))))
              (when (> top 0)
                (insert (propertize " " 'display
                                    (list 'space :height (list top))))
                (insert "\n"))
              (when (> left 0)
                (insert (propertize " " 'display
                                    (list 'space :width (list left)))))
              (insert-image image)
              (insert "\n"))
          ;; No cover yet: reserve the same centered square as an image.
          (let* ((target (or target 0))
                 (left (max 0 (/ (- body-px target) 2)))
                 (top (max 0 (/ (- body-h target) 2))))
            (when (> top 0)
              (insert (propertize " " 'display
                                  (list 'space :height (list top))))
              (insert "\n"))
            (when (and (> left 0) (> target 0))
              (insert (propertize " " 'display
                                  (list 'space :width (list left)))))
            (if (> target 0)
                (progn
                  (insert (propertize " " 'display
                                      (list 'space
                                            :width (list target)
                                            :height (list target))))
                  (insert "\n"))
              (soloist-panel--insert-centered
               "♪" 'soloist-panel-cover-only-glyph))))))))

(defun soloist-panel--progress-metrics ()
  "Return (BLOCKS . WIDTH) for the track progress bar.
WIDTH is in pixels on a graphical display and in columns otherwise."
  (pcase-let ((`(,win ,body-px ,body-cols ,graphic) (soloist-panel--layout)))
    (if (and graphic body-px (> body-px 0) (fboundp 'string-pixel-width))
        (let* ((char-px (max 1 (string-pixel-width "━")))
               (cover (or (soloist-panel--panel-cover-size win)
                          soloist-panel-cover-size))
               (available (max 132 (- body-px 80)))
               (target (min available
                            (max cover (round (* body-px 0.36)) 260)))
               (blocks (max 12 (min 96 (floor target char-px)))))
          (cons blocks (* blocks char-px)))
      (let ((blocks (max 4 (min 64 (- (or body-cols 80) 4)))))
        (cons blocks blocks)))))

(defun soloist-panel--progress-block-count ()
  "Return the number of blocks the track progress bar should use."
  (car (soloist-panel--progress-metrics)))

(defun soloist-panel--progress-bar-string (blocks)
  "Return a propertized progress bar string made of BLOCKS cells."
  (let* ((dur (soloist-panel--item-duration-ms))
         (pos (if (> dur 0)
                  (min dur (max 0 (soloist-panel--current-position-ms)))
                0))
         (played (if (> dur 0)
                     (min blocks (floor (* pos blocks) dur))
                   0)))
    (mapconcat
     (lambda (i)
       (propertize "━"
                   'face (if (< i played)
                             'soloist-panel-progress-played
                           'soloist-panel-progress-remaining)))
     (number-sequence 0 (1- (max 1 blocks)))
     "")))

(defun soloist-panel--insert-progress-line ()
  "Insert the centered track progress bar."
  (soloist-panel--insert-centered
   (soloist-panel--progress-bar-string
    (soloist-panel--progress-block-count))))

(defun soloist-panel--insert-status-line ()
  "Insert elapsed time, playback status and total duration under the bar.
Elapsed time starts at the bar's left edge, total duration ends at its
right edge, and the playback status is centered under the bar."
  (pcase-let* ((`(,_win ,body-px ,body-cols ,graphic)
                (soloist-panel--layout))
               (`(,blocks . ,bar-px) (soloist-panel--progress-metrics))
               (status (soloist-panel--status-info))
               (dur (soloist-panel--item-duration-ms))
               (pos (if (> dur 0)
                        (min dur (max 0 (soloist-panel--current-position-ms)))
                      0))
               (left-text (soloist-panel--format-time pos))
               (right-text (soloist-panel--format-time dur))
               (left (propertize left-text 'face 'soloist-panel-muted))
               (right (propertize right-text 'face 'soloist-panel-muted))
               (label (propertize (car status) 'face (cdr status))))
    (if (and graphic body-px (> body-px 0) (fboundp 'string-pixel-width))
        (let* ((bar-left (max 0 (/ (- body-px bar-px) 2)))
               (lw (string-pixel-width left))
               (sw (string-pixel-width label))
               (rw (string-pixel-width right))
               (status-x (+ bar-left (max 0 (/ (- bar-px sw) 2))))
               (right-x (+ bar-left (max 0 (- bar-px rw))))
               (gap1 (max 1 (- status-x (+ bar-left lw))))
               (gap2 (max 1 (- right-x (+ status-x sw)))))
          (when (> bar-left 0)
            (insert (propertize " " 'display
                                (list 'space :width (list bar-left)))))
          (insert left)
          (insert (propertize " " 'display
                              (list 'space :width (list gap1))))
          (insert label)
          (insert (propertize " " 'display
                              (list 'space :width (list gap2))))
          (insert right)
          (insert "\n"))
      (let* ((bar-left (max 0 (/ (- (or body-cols 80) blocks) 2)))
             (lw (string-width left))
             (sw (string-width label))
             (rw (string-width right))
             (status-x (+ bar-left (max 0 (/ (- blocks sw) 2))))
             (right-x (+ bar-left (max 0 (- blocks rw))))
             (gap1 (max 0 (- status-x (+ bar-left lw))))
             (gap2 (max 0 (- right-x (+ status-x sw)))))
        (insert (make-string bar-left ?\s))
        (insert left)
        (insert (make-string gap1 ?\s))
        (insert label)
        (insert (make-string gap2 ?\s))
        (insert right)
        (insert "\n")))))

(defun soloist-panel--insert-modes-line ()
  "Insert the shuffle, repeat, device and volume indicators."
  (let* ((shuffle (soloist-panel--shuffle-p))
         (repeat (soloist-panel--repeat))
         (repeat-on (not (equal repeat "off")))
         (active (and soloist-panel--connected (soloist-panel--active-p)))
         (line (concat
                (propertize "Shuffle: " 'face 'soloist-panel-muted)
                (propertize (if shuffle "on" "off")
                            'face (if shuffle
                                      'soloist-panel-mode-on
                                    'soloist-panel-mode-off))
                (propertize "   ·   " 'face 'soloist-panel-muted)
                (propertize "Repeat: " 'face 'soloist-panel-muted)
                (propertize (soloist-panel--repeat-label)
                            'face (if repeat-on
                                      'soloist-panel-mode-on
                                    'soloist-panel-mode-off))
                (propertize "   ·   " 'face 'soloist-panel-muted)
                (propertize "Device: " 'face 'soloist-panel-muted)
                (propertize (if active "active" "inactive")
                            'face (if active
                                      'soloist-panel-mode-on
                                    'soloist-panel-mode-off))
                (propertize "   ·   " 'face 'soloist-panel-muted)
                (propertize "Volume: " 'face 'soloist-panel-muted)
                (propertize (format "%d%%" (soloist-panel--volume))
                            'face 'soloist-panel-volume))))
    (soloist-panel--insert-centered line)))

(defun soloist-panel--refresh-progress-ui ()
  "Update the progress bar and status line in the panel buffer.
They are redrawn as one region so their shared boundary cannot make
either marker drift into the other block."
  (let ((buf (soloist-panel--panel-buffer)))
    (when (buffer-live-p buf)
      (with-current-buffer buf
        (when (and soloist-panel--bar-start soloist-panel--bar-end
                   soloist-panel--status-start soloist-panel--status-end
                   (marker-position soloist-panel--bar-start)
                   (marker-position soloist-panel--status-end))
          (let* ((inhibit-read-only t)
                 (start (marker-position soloist-panel--bar-start))
                 (end (marker-position soloist-panel--status-end)))
            (goto-char start)
            (delete-region start end)
            (let ((bar-start (point)))
              (soloist-panel--insert-progress-line)
              (let ((bar-end (point)))
                (soloist-panel--insert-status-line)
                (set-marker soloist-panel--bar-start bar-start)
                (set-marker soloist-panel--bar-end bar-end)
                (set-marker soloist-panel--status-start bar-end)
                (set-marker soloist-panel--status-end (point))))))))))

(defun soloist-panel--render-panel ()
  "Redraw the full panel in the current buffer."
  (let ((inhibit-read-only t)
        (status (soloist-panel--status-info))
        (item (soloist-panel--item)))
    (setq-local line-spacing 1)
    (kill-local-variable 'mode-line-format)
    (erase-buffer)
    (setq soloist-panel--bar-start nil
          soloist-panel--bar-end nil
          soloist-panel--status-start nil
          soloist-panel--status-end nil)
    (let ((win (get-buffer-window (current-buffer) t)))
      (setq soloist-panel--rendered-width
            (and win (soloist-panel--layout-signature win))))
    ;; Context/playlist at the very top, tiny and without a label.
    (when (nth 3 (soloist-panel--layout))
      (insert "\n"))
    (soloist-panel--insert-centered (soloist-panel--context-line)
                                    'soloist-panel-context)
    (insert "\n")
    ;; Cover.
    (when soloist-panel--show-cover
      (soloist-panel--insert-cover))
    (insert "\n")
    ;; Title and artist, centered exactly under the cover.
    (if item
        (progn
          (soloist-panel--insert-centered
           (or (soloist-panel--item-title) "Untitled")
           'soloist-panel-track-title)
          (let ((artists (soloist-panel--item-artists)))
            (when artists
              (soloist-panel--insert-centered
               (mapconcat #'identity artists ", ")
               'soloist-panel-track-artist))))
      (soloist-panel--insert-centered "Nothing playing"
                                      'soloist-panel-muted))
    (insert "\n")
    ;; Track progress bar (updated in place by the timer).
    (let ((start (point)))
      (soloist-panel--insert-progress-line)
      (setq soloist-panel--bar-start (copy-marker start)
            soloist-panel--bar-end (copy-marker (point))))
    ;; Status line directly under the bar (updated in place too).
    (let ((start (point)))
      (soloist-panel--insert-status-line)
      (setq soloist-panel--status-start (copy-marker start)
            soloist-panel--status-end (copy-marker (point))))
    (insert "\n")
    ;; Mode indicators.
    (soloist-panel--insert-modes-line)
    ;; Upcoming queue, shown inside this same buffer.
    (when (and soloist-panel--show-queue (not soloist-panel--cover-only))
      (insert "\n")
      (soloist-panel--insert-queue))
    ;; Connection/command messages.
    (let ((problems (soloist-panel--problems)))
      (when problems
        (insert "\n")
        (dolist (problem problems)
          (soloist-panel--insert-centered
           (concat "⚠ " problem) 'soloist-panel-error))))
    (insert "\n")
    ;; Help footer.
    (when soloist-panel--show-hints
      (soloist-panel--insert-hint-block))
    (goto-char (point-min))
    (set-buffer-modified-p nil)
    ;; Mode line status.
    (setq mode-line-process
          (concat " " (propertize (car status) 'face (cdr status))))
    (force-mode-line-update t)))

(defun soloist-panel--render-cover-only ()
  "Redraw the current buffer as a single large centered cover."
  (let ((inhibit-read-only t))
    (setq-local line-spacing 0)
    (setq-local mode-line-format nil)
    (erase-buffer)
    (setq soloist-panel--bar-start nil
          soloist-panel--bar-end nil
          soloist-panel--status-start nil
          soloist-panel--status-end nil)
    (let ((win (get-buffer-window (current-buffer) t)))
      (setq soloist-panel--rendered-width
            (and win (soloist-panel--layout-signature win))))
    (soloist-panel--insert-cover-only)
    (goto-char (point-min))
    (set-buffer-modified-p nil)
    (force-mode-line-update t)))

(defun soloist-panel--render ()
  "Redraw the panel buffer and update its mode line."
  (let ((buf (soloist-panel--panel-buffer)))
    (when (buffer-live-p buf)
      (with-current-buffer buf
        (if (and soloist-panel--cover-only soloist-panel--show-cover)
            (soloist-panel--render-cover-only)
          (soloist-panel--render-panel)))
      (let ((win (get-buffer-window buf t)))
        (when win
          (set-window-start win (with-current-buffer buf (point-min)))
          (set-window-vscroll win 0))))))

;;; Queue section

(defun soloist-panel--queue-max-width ()
  "Return the maximum column width of one queue row."
  (let* ((layout (soloist-panel--layout))
         (cols (or (nth 2 layout) 80)))
    (max 12 (min 72 (- cols 4)))))

(defun soloist-panel--queue-row (index entry width)
  "Return a propertized row for ENTRY at 1-based INDEX, truncated to WIDTH."
  (let* ((title (or (car entry) ""))
         (artist (cdr entry))
         (artist (if (and (stringp artist) (not (string-empty-p artist)))
                     artist
                   "Unknown artist"))
         (row (concat
               (propertize (format "%d  " index) 'face 'soloist-panel-muted)
               (propertize title 'face 'soloist-panel-queue-track)
               (propertize " — " 'face 'soloist-panel-muted)
               (propertize artist 'face 'soloist-panel-muted))))
    (if (> (string-width row) width)
        (truncate-string-to-width
         row width nil nil
         (propertize "…" 'face 'soloist-panel-muted))
      row)))

(defun soloist-panel--insert-queue ()
  "Insert the upcoming queue section into the current panel buffer."
  (soloist-panel--insert-centered "Queue" 'soloist-panel-queue-header)
  (let* ((width (soloist-panel--queue-max-width))
         (rows (if soloist-panel--queue
                   (let ((index 0)
                         result)
                     (dolist (entry soloist-panel--queue)
                       (setq index (1+ index))
                       (push (soloist-panel--queue-row index entry width)
                             result))
                     (nreverse result))
                 (list (propertize "Nothing queued"
                                   'face 'soloist-panel-muted))))
         (rows (append rows
                       (make-list (max 0 (- soloist-panel--queue-size
                                            (length rows)))
                                  "")))
         (graphic (nth 3 (soloist-panel--layout)))
         (block-px 0)
         (block-cols 0))
    ;; Keep the rows left-aligned in a single centered block.
    (dolist (row rows)
      (let ((measure (soloist-panel--text-measure row graphic)))
        (setq block-px (max block-px (car measure))
              block-cols (max block-cols (cdr measure)))))
    (dolist (row rows)
      (soloist-panel--insert-indent block-px block-cols)
      (insert row)
      (insert "\n"))))

;;; Interactive controls

(defun soloist-panel-toggle ()
  "Play or pause."
  (interactive)
  (if (soloist-panel--playing-p)
      (soloist-panel--send-pause)
    (soloist-panel--send-play)))

(defun soloist-panel-play ()
  "Resume playback."
  (interactive)
  (soloist-panel--send-play))

(defun soloist-panel-pause ()
  "Pause playback."
  (interactive)
  (soloist-panel--send-pause))

(defun soloist-panel-next ()
  "Skip to the next track."
  (interactive)
  (soloist-panel--send-next))

(defun soloist-panel-previous ()
  "Skip to the previous track."
  (interactive)
  (soloist-panel--send-prev))

(defun soloist-panel--seek-fraction (fraction)
  "Seek to fractional position FRACTION (0..1) of the current track."
  (let ((dur (soloist-panel--item-duration-ms)))
    (when (> dur 0)
      (soloist-panel--send-seek-ms (* fraction dur)))))

(defun soloist-panel-seek-to-ms (ms)
  "Seek to MS milliseconds."
  (interactive "nPosition in ms: ")
  (soloist-panel--send-seek-ms ms))

(defun soloist-panel--seek-relative-seconds (seconds)
  "Seek by SECONDS relative to the current position."
  (soloist-panel--send-seek-ms
   (+ (soloist-panel--current-position-ms) (* seconds 1000.0))))

(defun soloist-panel-seek-forward (&optional arg)
  "Seek forward 5 seconds, or ARG times that."
  (interactive "p")
  (soloist-panel--seek-relative-seconds (* 5 (or arg 1))))

(defun soloist-panel-seek-backward (&optional arg)
  "Seek backward 5 seconds, or ARG times that."
  (interactive "p")
  (soloist-panel--seek-relative-seconds (* -5 (or arg 1))))

(defun soloist-panel-seek-forward-15 ()
  "Seek forward 15 seconds."
  (interactive)
  (soloist-panel--seek-relative-seconds 15))

(defun soloist-panel-seek-backward-15 ()
  "Seek backward 15 seconds."
  (interactive)
  (soloist-panel--seek-relative-seconds -15))

(defun soloist-panel--set-volume (volume)
  "Set volume to VOLUME percent."
  (soloist-panel--send-volume volume))

(defun soloist-panel-volume-up (&optional arg)
  "Increase volume by 5%, or ARG times that."
  (interactive "p")
  (soloist-panel--send-volume (+ (soloist-panel--volume) (* 5 (or arg 1)))))

(defun soloist-panel-volume-down (&optional arg)
  "Decrease volume by 5%, or ARG times that."
  (interactive "p")
  (soloist-panel--send-volume (- (soloist-panel--volume) (* 5 (or arg 1)))))

(defun soloist-panel-toggle-shuffle ()
  "Toggle shuffle."
  (interactive)
  (soloist-panel--send-shuffle (not (soloist-panel--shuffle-p))))

(defun soloist-panel-cycle-repeat ()
  "Cycle repeat mode: off -> context -> track -> off."
  (interactive)
  (pcase (soloist-panel--repeat)
    ("off" (soloist-panel--send-repeat "context"))
    ("context" (soloist-panel--send-repeat "track"))
    (_ (soloist-panel--send-repeat "off"))))

(defun soloist-panel-activate ()
  "Make Soloist the active Spotify Connect device."
  (interactive)
  (soloist-panel--send-activate))

(defun soloist-panel-deactivate ()
  "Make Soloist give up active Spotify Connect device status."
  (interactive)
  (soloist-panel--send-deactivate))

(defun soloist-panel-toggle-hints ()
  "Toggle the key hints below the panel and remember the choice."
  (interactive)
  (setq soloist-panel--show-hints (not soloist-panel--show-hints))
  (soloist-panel--save-config)
  (let ((buf (soloist-panel--panel-buffer)))
    (when (buffer-live-p buf)
      (with-current-buffer buf
        (soloist-panel--render)))))

(defun soloist-panel-toggle-cover-only ()
  "Toggle the mode that shows only a large centered cover."
  (interactive)
  (if (not soloist-panel--show-cover)
      (message "Cover art is disabled in settings")
    (setq soloist-panel--cover-only (not soloist-panel--cover-only))
    (let ((buf (soloist-panel--panel-buffer)))
      (when (buffer-live-p buf)
        (with-current-buffer buf
          (soloist-panel--render))))
    (message "Cover-only mode %s"
             (if soloist-panel--cover-only "on" "off"))))

(defun soloist-panel-toggle-queue ()
  "Show or hide the upcoming queue inside the panel buffer."
  (interactive)
  (setq soloist-panel--show-queue (not soloist-panel--show-queue))
  (when (and soloist-panel--show-queue
             (not soloist-panel--cover-only)
             soloist-panel--connected)
    (soloist-panel--send-command "get_queue"))
  (let ((buf (soloist-panel--panel-buffer)))
    (when (buffer-live-p buf)
      (with-current-buffer buf
        (soloist-panel--render)))))

;;; Soloist process and WebSocket lifecycle

(defvar soloist-panel--last-connect-attempt 0
  "Float time of the last connection attempt.")
(defvar soloist-panel--connect-started-at 0
  "Float time when the current WebSocket connection attempt started.")
(defvar soloist-panel--auto-start-allowed t
  "Non-nil when the panel may automatically start Soloist.")

(defun soloist-panel--launch-soloist ()
  "Start Soloist detached with its WebSocket API.
Return non-nil on success."
  (let* ((configured soloist-panel-soloist-program)
         (program (cond
                   ((and configured (file-executable-p configured)) configured)
                   ((executable-find "soloist"))
                   (t nil))))
    (setq soloist-panel--last-start-attempt (float-time))
    (if (not program)
        (progn
          (setq soloist-panel--last-start-attempt 0)
          (message "soloist-panel: soloist executable not found: %s" configured)
          nil)
      (condition-case err
          (progn
            (make-directory (file-name-directory soloist-panel-log-file) t)
            (let ((command
                   (format "exec %s --device-name %s --ws %s >> %s 2>&1"
                           (shell-quote-argument program)
                           (shell-quote-argument soloist-panel-device-name)
                           (shell-quote-argument soloist-panel-ws-bind)
                           (shell-quote-argument soloist-panel-log-file))))
              (call-process "setsid" nil 0 nil "-f" "sh" "-c" command))
            t)
        (error
         (setq soloist-panel--last-start-attempt 0)
         (message "soloist-panel: could not start player: %s"
                  (error-message-string err))
         nil)))))

(defun soloist-panel--set-connection-message (message-text)
  "Set connection-related MESSAGE-TEXT and redraw if it changed."
  (unless (equal message-text soloist-panel--last-error)
    (setq soloist-panel--last-error message-text)
    (when (buffer-live-p (soloist-panel--panel-buffer))
      (soloist-panel--render))
    (soloist-panel--mpris-notify)))

(defun soloist-panel--ensure-connection ()
  "Connect to Soloist (or start it) when disconnected."
  (when (eq soloist-panel--connection-state 'disconnected)
    (let* ((now (float-time))
           (addr (soloist-panel--ws-address))
           (running (and soloist-panel--auto-start
                         (soloist-panel--soloist-running-p)))
           (since-start (and (> soloist-panel--last-start-attempt 0)
                             (- now soloist-panel--last-start-attempt))))
      (cond
       ((and addr (<= (- now soloist-panel--last-connect-attempt) 1.5))
        nil)
       (addr
        (setq soloist-panel--last-connect-attempt now
              soloist-panel--connect-started-at now)
        (soloist-panel--ws-connect (car addr) (cdr addr)))
       ((not soloist-panel--auto-start)
        (let ((configured (string-trim
                           (or soloist-panel-connect-address ""))))
          (soloist-panel--set-connection-message
           (if (or (string-empty-p configured)
                   (string-equal-ignore-case configured "auto"))
               "No running player found. Start Soloist with --ws or set a server address in settings (S)."
             (format "Cannot connect to %s. Check the server address in settings (S)."
                     configured)))))
       ((and since-start (< since-start 8.0))
        (if (and running (> since-start 6.0))
            (soloist-panel--set-connection-message
             "Player is running without WebSocket. Press R to restart it with --ws.")
          (soloist-panel--set-connection-message "Starting player…")))
       (running
        (soloist-panel--set-connection-message
         "Player is running without WebSocket. Press R to restart it with --ws."))
       (soloist-panel--auto-start-allowed
        (setq soloist-panel--auto-start-allowed nil)
        (if (soloist-panel--launch-soloist)
            (soloist-panel--set-connection-message "Starting player…")
          (soloist-panel--set-connection-message
           "Could not start player. Check the program path and press R.")))
       (t
        (soloist-panel--set-connection-message
         "Player is not running. Press g to retry or R to start it."))))))

(defun soloist-panel--tick ()
  "Periodic timer callback: connection upkeep and progress refresh."
  (when (buffer-live-p (soloist-panel--panel-buffer))
    (when (and (eq soloist-panel--connection-state 'connecting)
               (> (- (float-time) soloist-panel--connect-started-at) 5.0))
      (soloist-panel--ws-close)
      (soloist-panel--on-disconnect
       "Player WebSocket connection timed out"))
    (soloist-panel--ensure-connection)
    (soloist-panel--refresh-progress-ui)))

(defun soloist-panel--start-timer ()
  "Start the periodic refresh timer."
  (unless (and soloist-panel--tick-timer (timerp soloist-panel--tick-timer))
    (setq soloist-panel--tick-timer
          (run-at-time 0.2 0.5 #'soloist-panel--tick))))

(defun soloist-panel-reconnect ()
  "Reconnect to Soloist's WebSocket API."
  (interactive)
  (soloist-panel--ws-close)
  (setq soloist-panel--last-connect-attempt 0
        soloist-panel--connect-started-at 0
        soloist-panel--last-start-attempt 0
        soloist-panel--auto-start-allowed soloist-panel--auto-start)
  (soloist-panel--set-connection-message "Connecting to player…")
  (soloist-panel--ensure-connection))

(defun soloist-panel--wait-pid-dead (pid seconds)
  "Wait up to SECONDS for PID to disappear."
  (let ((deadline (+ (float-time) seconds)))
    (while (and (< (float-time) deadline)
                (file-directory-p (format "/proc/%d" pid)))
      (accept-process-output nil 0.05))))

(defun soloist-panel-restart-soloist ()
  "Restart Soloist with the WebSocket API enabled.
When auto-start is off, reconnect to the running player instead."
  (interactive)
  (if (not soloist-panel--auto-start)
      (progn
        (message "Auto-start is off; reconnecting to the running player")
        (soloist-panel-reconnect))
    (soloist-panel--ws-close)
    (setq soloist-panel--last-command-error nil)
    (soloist-panel--set-connection-message "Restarting player…")
    (let ((pid (soloist-panel--pid)))
      (when (and pid (> pid 0)
                 (file-directory-p (format "/proc/%d" pid)))
        (ignore-errors (signal-process pid 'SIGTERM))
        (soloist-panel--wait-pid-dead pid 4.0)
        (when (file-directory-p (format "/proc/%d" pid))
          (ignore-errors (signal-process pid 'SIGKILL))
          (soloist-panel--wait-pid-dead pid 1.0))))
    (dolist (name '("ws.addr" "ws.port"))
      (ignore-errors (delete-file (expand-file-name name soloist-panel-data-dir))))
    (setq soloist-panel--last-connect-attempt 0
          soloist-panel--connect-started-at 0
          soloist-panel--last-start-attempt 0
          soloist-panel--auto-start-allowed nil)
    (if (soloist-panel--launch-soloist)
        (soloist-panel--set-connection-message "Starting player…")
      (soloist-panel--set-connection-message
       "Could not start player. Check the program path and press R."))))

(defun soloist-panel--window-size-change (frame)
  "Redraw the panel when its window size changed on FRAME."
  (let* ((buf (soloist-panel--panel-buffer))
         (win (and (buffer-live-p buf) (get-buffer-window buf frame))))
    (when win
      (let ((signature (soloist-panel--layout-signature win)))
        (unless (equal signature soloist-panel--rendered-width)
          (with-current-buffer buf
            (soloist-panel--render)))))))

(defun soloist-panel--cleanup ()
  "Release resources when the panel buffer is killed."
  (when (timerp soloist-panel--tick-timer)
    (cancel-timer soloist-panel--tick-timer))
  (setq soloist-panel--tick-timer nil)
  (soloist-panel--cancel-cover-download)
  (soloist-panel--flush-rendered-image)
  (soloist-panel--ws-close)
  (soloist-panel--unregister-mpris)
  (remove-hook 'window-size-change-functions
               #'soloist-panel--window-size-change)
  (set-marker soloist-panel--bar-start nil)
  (set-marker soloist-panel--bar-end nil)
  (set-marker soloist-panel--status-start nil)
  (set-marker soloist-panel--status-end nil)
  ;; Drop all state that is only useful while the panel buffer exists, so
  ;; closing the panel leaves no playback data or image cache behind.
  (setq soloist-panel--device-name nil
        soloist-panel--auth-active nil
        soloist-panel--playback nil
        soloist-panel--position nil
        soloist-panel--track-uri nil
        soloist-panel--track-id "/org/mpris/MediaPlayer2/TrackList/NoTrack"
        soloist-panel--cover-url nil
        soloist-panel--cover-file nil
        soloist-panel--cover-failed nil
        soloist-panel--rendered-width nil
        soloist-panel--queue nil
        soloist-panel--show-queue nil
        soloist-panel--autoplay-p nil
        soloist-panel--queue-next nil
        soloist-panel--last-error nil
        soloist-panel--last-command-error nil
        soloist-panel--rx ""
        soloist-panel--ws-handshake nil
        soloist-panel--ws-frag nil)
  ;; Reclaim the just-dropped text, process and image objects promptly.
  (ignore-errors (garbage-collect)))

;;; Config file

(defun soloist-panel--read-config-file (file)
  "Return the settings alist stored in FILE, or nil."
  (ignore-errors
    (with-temp-buffer
      (insert-file-contents file)
      (goto-char (point-min))
      (let ((settings (read (current-buffer))))
        (and (proper-list-p settings) settings)))))

(defun soloist-panel--config-alist ()
  "Return the current panel settings as a readable alist."
  (let (keybindings)
    (dolist (spec soloist-panel--key-specs)
      (let* ((id (car spec))
             (key (cdr (assq id soloist-panel--keybindings))))
        (when (stringp key)
          (push (cons id key) keybindings))))
    (list (cons 'show-hints (and soloist-panel--show-hints t))
          (cons 'show-cover (and soloist-panel--show-cover t))
          (cons 'auto-start (and soloist-panel--auto-start t))
          (cons 'device-name (or soloist-panel-device-name
                                 soloist-panel--default-device-name))
          (cons 'connect-address
                (or soloist-panel-connect-address
                    soloist-panel--default-connect-address))
          (cons 'keybindings (nreverse keybindings)))))

(defun soloist-panel--save-config ()
  "Write the current panel settings to `soloist-panel-config-file'."
  (let ((file soloist-panel-config-file)
        (tmp (concat soloist-panel-config-file ".tmp")))
    (condition-case err
        (progn
          (make-directory (file-name-directory file) t)
          (with-temp-file tmp
            (insert ";;; soloist-panel.el --- User configuration -*- lexical-binding: t; -*-\n"
                    ";; Created automatically on first launch.\n"
                    ";; Edit settings from the panel with S, or change the values below.\n\n")
            (let ((print-length nil)
                  (print-level nil)
                  (print-escape-newlines t)
                  (first t))
              (insert "(")
              (dolist (entry (soloist-panel--config-alist))
                (if first
                    (setq first nil)
                  (insert "\n "))
                (insert "(" (prin1-to-string (car entry))
                        " . " (prin1-to-string (cdr entry)) ")"))
              (insert ")\n")))
          (rename-file tmp file t))
      (error
       (ignore-errors (delete-file tmp))
       (message "soloist-panel: could not save config: %s"
                (error-message-string err))))))

(defun soloist-panel--validate-keybindings (entries)
  "Return validated custom key bindings from raw ENTRIES."
  (let ((candidates nil)
        (seen-actions nil)
        (seen-keys nil))
    (when (proper-list-p entries)
      (dolist (entry entries)
        (when (and (consp entry)
                   (symbolp (car entry))
                   (stringp (cdr entry))
                   (soloist-panel--key-spec (car entry))
                   (not (memq (car entry) seen-actions)))
          (let* ((id (car entry))
                 (key (soloist-panel--normalize-key (cdr entry)))
                 (parsed (and key (ignore-errors (kbd key))))
                 (reserved (equal parsed (kbd "RET")))
                 (alias-conflict
                  (cl-loop for alias in soloist-panel--key-aliases
                           for alias-id = (car alias)
                           when (and (not (eq alias-id id))
                                     (equal parsed
                                            (ignore-errors
                                              (kbd (cdr alias)))))
                           return t)))
            (when (and parsed (not reserved) (not alias-conflict)
                       (not (member parsed seen-keys)))
              (push id seen-actions)
              (push parsed seen-keys)
              (push (cons id key) candidates)))))
      ;; Resolve swaps before rejecting collisions with default keys, and
      ;; repeat if dropping one binding makes another default collide.
      (let ((changed t))
        (while changed
          (setq changed nil)
          (let ((effective
                 (mapcar
                  (lambda (spec)
                    (let* ((id (car spec))
                           (custom (assq id candidates)))
                      (cons id
                            (ignore-errors
                              (kbd (if custom
                                       (cdr custom)
                                     (nth 1 spec)))))))
                  soloist-panel--key-specs)))
            (dolist (entry candidates)
              (let ((id (car entry))
                    (key (ignore-errors (kbd (cdr entry)))))
                (when (cl-loop for other in effective
                               for other-id = (car other)
                               for other-key = (cdr other)
                               when (and (not (eq other-id id))
                                         (equal key other-key))
                               return t)
                  (setq candidates (assq-delete-all id candidates)
                        changed t)))))))
      (let (result)
        (dolist (spec soloist-panel--key-specs)
          (let ((entry (assq (car spec) candidates)))
            (when entry (push entry result))))
        (nreverse result)))))

(defun soloist-panel--apply-config (settings)
  "Apply parsed SETTINGS; missing keys fall back to defaults."
  (let ((settings (and (listp settings) settings)))
    (setq soloist-panel--show-hints
          (if (assq 'show-hints settings)
              (and (cdr (assq 'show-hints settings)) t)
            t)
          soloist-panel--show-cover
          (if (assq 'show-cover settings)
              (and (cdr (assq 'show-cover settings)) t)
            t)
          soloist-panel--auto-start
          (if (assq 'auto-start settings)
              (and (cdr (assq 'auto-start settings)) t)
            t))
    (let ((name (cdr (assq 'device-name settings))))
      (setq soloist-panel-device-name
            (if (and (stringp name)
                     (not (string-empty-p (string-trim name))))
                (string-trim name)
              soloist-panel--default-device-name)))
    (let ((address (cdr (assq 'connect-address settings))))
      (setq soloist-panel-connect-address
            (if (and (stringp address)
                     (not (string-empty-p (string-trim address))))
                (string-trim address)
              soloist-panel--default-connect-address)))
    (setq soloist-panel--keybindings
          (soloist-panel--validate-keybindings
           (cdr (assq 'keybindings settings))))
    (unless soloist-panel--show-cover
      (setq soloist-panel--cover-only nil)
      (soloist-panel--cancel-cover-download)
      (soloist-panel--flush-rendered-image)
      (setq soloist-panel--cover-url nil
            soloist-panel--cover-file nil
            soloist-panel--cover-failed nil)))
  (soloist-panel--install-keymap))

(defun soloist-panel--load-config ()
  "Load panel settings from `soloist-panel-config-file'.
Move a legacy config file on first use.  Return non-nil when the
config was missing and defaults were created (first launch)."
  (let* ((file soloist-panel-config-file)
         (legacy soloist-panel--legacy-config-file)
         (legacy-p (and (not (equal file legacy))
                        (not (file-exists-p file))
                        (file-exists-p legacy)))
         (first-run (and (not (file-exists-p file)) (not legacy-p)))
         (settings (cond
                    ((file-exists-p file)
                     (soloist-panel--read-config-file file))
                    (legacy-p
                     (soloist-panel--read-config-file legacy))
                    (t nil))))
    (soloist-panel--apply-config settings)
    (cond
     (first-run
      (soloist-panel--save-config))
     (legacy-p
      (soloist-panel--save-config)
      (ignore-errors (delete-file legacy))
      (let ((dir (file-name-directory legacy)))
        (when (and (stringp dir) (file-directory-p dir))
          (ignore-errors (delete-directory dir))))))
    first-run))

;;; Settings and key binding menus

(defun soloist-panel--settings-key (key)
  "Return KEY formatted as a visual menu button."
  (propertize (format "[%s]" key) 'face 'soloist-panel-key))

(defun soloist-panel--settings-on-off (enabled)
  "Return a colored ON/OFF label for ENABLED."
  (propertize (format "%-4s" (if enabled "ON" "OFF"))
              'face (if enabled
                        'soloist-panel-mode-on
                      'soloist-panel-mode-off)))

(defun soloist-panel--settings-toggle-row (label enabled key action)
  "Insert a settings toggle row for LABEL with KEY and ACTION."
  (insert "  " (format "%-22s" (concat label ":")))
  (insert (soloist-panel--settings-on-off enabled))
  (insert " " (soloist-panel--settings-key key) " " action "\n"))

(defun soloist-panel--settings-field-row (label value key action)
  "Insert an editable settings row for LABEL with VALUE, KEY and ACTION."
  (insert "    " (format "%-17s" (concat label ":")))
  (insert (propertize value 'face 'soloist-panel-key))
  (insert "   " (soloist-panel--settings-key key) " " action "\n"))

(defun soloist-panel--render-settings ()
  "Draw the settings menu in the current buffer."
  (let ((inhibit-read-only t)
        (pos (point)))
    (erase-buffer)
    (insert (propertize "soloist-panel Settings\n"
                        'face 'soloist-panel-queue-header))
    (insert (propertize "======================\n\n"
                        'face 'soloist-panel-muted))
    (soloist-panel--settings-toggle-row
     "Auto-start player" soloist-panel--auto-start "t" "toggle")
    (if soloist-panel--auto-start
        (progn
          (insert (propertize
                   "    Starts Soloist automatically when the panel opens.\n"
                   'face 'soloist-panel-muted))
          (soloist-panel--settings-field-row
           "Device name" soloist-panel-device-name "e" "edit"))
      (insert (propertize
               "    Connects to a Soloist player that is already running.\n"
               'face 'soloist-panel-muted))
      (soloist-panel--settings-field-row
       "Server address" soloist-panel-connect-address "e" "edit")
      (insert (propertize
               "    Use HOST:PORT, or \"auto\" for the local ws.addr / ws.port files.\n"
               'face 'soloist-panel-muted)))
    (insert "\n")
    (soloist-panel--settings-toggle-row
     "Show cover art" soloist-panel--show-cover "c" "toggle")
    (insert (propertize
             "    Hides the cover, the cover-only shortcut and cover-only view.\n"
             'face 'soloist-panel-muted))
    (insert "\n")
    (insert "  " (soloist-panel--settings-key "k") " "
            (propertize "Key bindings and hints" 'face 'soloist-panel-key) "\n")
    (insert (propertize
             "    View the hint footer and rebind any panel shortcut.\n"
             'face 'soloist-panel-muted))
    (insert "\n")
    (insert "  " (soloist-panel--settings-key "q") " Close settings\n")
    (insert "\n")
    (insert (propertize "Changes are saved automatically.\n"
                        'face 'soloist-panel-muted))
    (goto-char (min (max (point-min) pos) (point-max)))))

(defun soloist-panel--keys-action-at-point ()
  "Return the action ID on the current keybindings line, if any."
  (get-text-property
   (save-excursion (beginning-of-line) (point))
   'soloist-panel-key-action))

(defun soloist-panel--render-keys (&optional action)
  "Draw the keybindings and hint preview in the current buffer.
Return to ACTION's row when non-nil, otherwise keep the current row."
  (let ((inhibit-read-only t)
        (target (or action (soloist-panel--keys-action-at-point))))
    (erase-buffer)
    (insert (propertize "soloist-panel Key Bindings and Hints\n"
                        'face 'soloist-panel-queue-header))
    (insert (propertize "====================================\n\n"
                        'face 'soloist-panel-muted))
    (insert (propertize
             (concat
              "Move with n/p or arrows.  Press RET or SPC to rebind the action at point.\n"
              "Press d to reset it to its default, r to reset all bindings.\n"
              "Press q to return to settings.  Changes are saved automatically.\n\n")
             'face 'soloist-panel-muted))
    (dolist (group soloist-panel--key-groups)
      (insert (propertize group 'face 'soloist-panel-hint-group) "\n")
      (dolist (spec soloist-panel--key-specs)
        (when (equal (nth 3 spec) group)
          (let* ((id (car spec))
                 (label (nth 4 spec))
                 (key (or (soloist-panel--effective-key id) "?"))
                 (custom (assq id soloist-panel--keybindings))
                 (disabled (and (eq id 'cover-only)
                                (not soloist-panel--show-cover)))
                 (start (point)))
            (insert "  " (format "%-38s" label))
            (insert (propertize (format "%-14s" key)
                                'face (if disabled
                                          'soloist-panel-mode-off
                                        'soloist-panel-key)))
            (insert (propertize
                     (cond
                      (disabled "disabled (cover art is off)")
                      (custom (format "custom, default %s" (nth 1 spec)))
                      (t ""))
                     'face 'soloist-panel-muted))
            (add-text-properties start (point)
                                 (list 'soloist-panel-key-action id))
            (insert "\n"))))
      (insert "\n"))
    (insert (propertize "Hint preview\n" 'face 'soloist-panel-queue-header))
    (insert (propertize "------------\n" 'face 'soloist-panel-muted))
    (dolist (line (soloist-panel--hint-lines))
      (insert "  " line "\n"))
    (goto-char (point-min))
    (let ((pos (and target
                    (text-property-any (point-min) (point-max)
                                       'soloist-panel-key-action target))))
      (if pos
          (goto-char pos)
        (soloist-panel-keys-next)))))

(defun soloist-panel--refresh-panel-buffer ()
  "Redraw the panel buffer if it exists."
  (let ((buf (soloist-panel--panel-buffer)))
    (when (buffer-live-p buf)
      (with-current-buffer buf
        (soloist-panel--render)))))

(defun soloist-panel--refresh-settings-buffer ()
  "Redraw the settings buffer if it exists."
  (let ((buf (soloist-panel--settings-buffer)))
    (when (buffer-live-p buf)
      (with-current-buffer buf
        (soloist-panel--render-settings)))))

(defun soloist-panel--refresh-keys-buffer (&optional action)
  "Redraw the keybindings buffer if it exists.
Keep ACTION's row selected when non-nil."
  (let ((buf (soloist-panel--keys-buffer)))
    (when (buffer-live-p buf)
      (with-current-buffer buf
        (soloist-panel--render-keys action)))))

(defun soloist-panel--apply-cover-settings ()
  "Apply the current cover visibility to the panel."
  (if soloist-panel--show-cover
      (soloist-panel--ensure-cover)
    (setq soloist-panel--cover-only nil)
    (soloist-panel--cancel-cover-download)
    (soloist-panel--flush-rendered-image)
    (setq soloist-panel--cover-url nil
          soloist-panel--cover-file nil
          soloist-panel--cover-failed nil))
  (soloist-panel--install-keymap)
  (soloist-panel--refresh-panel-buffer)
  (soloist-panel--refresh-settings-buffer)
  (soloist-panel--refresh-keys-buffer))

(defun soloist-panel--apply-connection-settings ()
  "Reconnect after auto-start or server address settings changed."
  (when (buffer-live-p (soloist-panel--panel-buffer))
    (soloist-panel-reconnect)
    (soloist-panel--refresh-panel-buffer))
  (soloist-panel--refresh-settings-buffer)
  (soloist-panel--refresh-keys-buffer))

(defun soloist-panel-settings-toggle-auto-start ()
  "Toggle whether the panel starts Soloist or connects to a running one."
  (interactive)
  (setq soloist-panel--auto-start (not soloist-panel--auto-start))
  (soloist-panel--save-config)
  (soloist-panel--apply-connection-settings)
  (message "Auto-start %s"
           (if soloist-panel--auto-start "on" "off")))

(defun soloist-panel-settings-toggle-cover ()
  "Toggle whether cover art is shown in the panel."
  (interactive)
  (setq soloist-panel--show-cover (not soloist-panel--show-cover))
  (soloist-panel--save-config)
  (soloist-panel--apply-cover-settings)
  (message "Cover art %s"
           (if soloist-panel--show-cover "shown" "hidden")))

(defun soloist-panel-settings-edit-field ()
  "Edit the device name or server address for the current mode."
  (interactive)
  (if soloist-panel--auto-start
      (let ((name (string-trim
                   (read-string "Device name: " soloist-panel-device-name))))
        (if (string-empty-p name)
            (message "Device name cannot be empty")
          (setq soloist-panel-device-name name)
          (soloist-panel--save-config)
          (soloist-panel--refresh-settings-buffer)
          (soloist-panel--refresh-panel-buffer)
          (message "Device name set to %s (used when Soloist starts)" name)))
    (let* ((input (string-trim
                   (read-string "Server address (HOST:PORT or auto): "
                                soloist-panel-connect-address)))
           (address (if (or (string-empty-p input)
                            (string-equal-ignore-case input "auto"))
                        soloist-panel--default-connect-address
                      input)))
      (unless (or (string-equal-ignore-case address "auto")
                  (soloist-panel--parse-connect-address address))
        (user-error "Enter HOST:PORT or auto"))
      (setq soloist-panel-connect-address address)
      (soloist-panel--save-config)
      (soloist-panel--apply-connection-settings)
      (message "Server address set to %s" address))))

(defun soloist-panel-keys-next ()
  "Move to the next key binding row."
  (interactive)
  (end-of-line)
  (let (found)
    (while (and (not found) (zerop (forward-line 1)))
      (when (get-text-property (point) 'soloist-panel-key-action)
        (setq found (point))))
    (if found
        (goto-char found)
      (message "End of key bindings"))))

(defun soloist-panel-keys-previous ()
  "Move to the previous key binding row."
  (interactive)
  (beginning-of-line)
  (let (found)
    (while (and (not found) (zerop (forward-line -1)))
      (when (get-text-property (point) 'soloist-panel-key-action)
        (setq found (point))))
    (if found
        (goto-char found)
      (message "Start of key bindings"))))

(defun soloist-panel-keys-rebind (&optional action)
  "Prompt for a new key for ACTION or the action on the current line."
  (interactive)
  (let ((action (or action (soloist-panel--keys-action-at-point))))
    (unless action
      (user-error "Move to an action line first"))
    (let* ((old (or (soloist-panel--effective-key action) "?"))
           (event (read-key-sequence
                   (format "Press new key for %s (currently %s, C-g cancels): "
                           (soloist-panel--key-label action) old)))
           (description (and event (> (length event) 0)
                             (key-description event))))
      (when description
        (let* ((normalized (soloist-panel--normalize-key description))
               (old-normalized (soloist-panel--normalize-key old)))
          (cond
           ((string-match-p "\\(?:\\`\\| \\)C-g\\'" description)
            (message "Key rebinding cancelled"))
           ((null normalized)
            (message "Invalid key: %s" description))
           ((equal normalized old-normalized)
            (message "%s stays on %s"
                     (soloist-panel--key-label action) normalized))
           (t
            (let ((owner (soloist-panel--key-in-use normalized action)))
              (if owner
                  (message "%s is already used by %s" normalized
                           (if (eq owner 'reserved)
                               "the panel"
                             (soloist-panel--key-label owner)))
                (setq soloist-panel--keybindings
                      (cons (cons action normalized)
                            (assq-delete-all action
                                             soloist-panel--keybindings)))
                (soloist-panel--save-config)
                (soloist-panel--install-keymap)
                (soloist-panel--refresh-panel-buffer)
                (soloist-panel--refresh-settings-buffer)
                (soloist-panel--refresh-keys-buffer action)
                (message "%s is now %s"
                         (soloist-panel--key-label action)
                         normalized))))))))))

(defun soloist-panel-keys-reset-action (&optional action)
  "Reset ACTION or the action on the current line to its default key."
  (interactive)
  (let ((action (or action (soloist-panel--keys-action-at-point))))
    (unless action
      (user-error "Move to an action line first"))
    (let ((default (nth 1 (soloist-panel--key-spec action))))
      (if (not (assq action soloist-panel--keybindings))
          (message "%s already uses the default key %s"
                   (soloist-panel--key-label action) default)
        (let ((owner (soloist-panel--key-in-use default action)))
          (if owner
              (message "Default key %s is already used by %s" default
                       (if (eq owner 'reserved)
                           "the panel"
                         (soloist-panel--key-label owner)))
            (setq soloist-panel--keybindings
                  (assq-delete-all action soloist-panel--keybindings))
            (soloist-panel--save-config)
            (soloist-panel--install-keymap)
            (soloist-panel--refresh-panel-buffer)
            (soloist-panel--refresh-settings-buffer)
            (soloist-panel--refresh-keys-buffer action)
            (message "%s reset to %s"
                     (soloist-panel--key-label action) default)))))))

(defun soloist-panel-keys-reset-all ()
  "Reset all panel shortcuts to their default keys."
  (interactive)
  (let ((selected (soloist-panel--keys-action-at-point)))
    (when (y-or-n-p "Reset all key bindings to defaults? ")
      (setq soloist-panel--keybindings nil)
      (soloist-panel--save-config)
      (soloist-panel--install-keymap)
      (soloist-panel--refresh-panel-buffer)
      (soloist-panel--refresh-settings-buffer)
      (soloist-panel--refresh-keys-buffer selected)
      (message "All key bindings reset to defaults"))))

(defun soloist-panel--show-panel-buffer ()
  "Return from a menu buffer to the panel buffer."
  (let ((panel (soloist-panel--panel-buffer)))
    (if (buffer-live-p panel)
        (progn
          (switch-to-buffer panel)
          (soloist-panel--render)
          panel)
      (quit-window))))

(defun soloist-panel-close-settings ()
  "Close the settings menu and return to the panel."
  (interactive)
  (soloist-panel--show-panel-buffer))

(defun soloist-panel-open-settings ()
  "Open the panel settings menu."
  (interactive)
  (let ((buf (or (soloist-panel--settings-buffer)
                (generate-new-buffer soloist-panel--settings-buffer-name))))
    (with-current-buffer buf
      (unless (derived-mode-p 'soloist-panel-settings-mode)
        (soloist-panel-settings-mode))
      (soloist-panel--render-settings))
    (switch-to-buffer buf)
    buf))

(defun soloist-panel-open-keys ()
  "Open the keybindings and hint preview menu."
  (interactive)
  (let ((buf (or (soloist-panel--keys-buffer)
                (generate-new-buffer soloist-panel--keys-buffer-name))))
    (with-current-buffer buf
      (unless (derived-mode-p 'soloist-panel-keys-mode)
        (soloist-panel-keys-mode))
      (soloist-panel--render-keys))
    (switch-to-buffer buf)
    buf))

(defun soloist-panel-close-keys ()
  "Close the keybindings menu and return to settings."
  (interactive)
  (let ((settings (soloist-panel--settings-buffer)))
    (if (buffer-live-p settings)
        (progn
          (switch-to-buffer settings)
          (with-current-buffer settings
            (soloist-panel--render-settings)))
      (soloist-panel--show-panel-buffer))))

(defvar soloist-panel-settings-mode-map
  (let ((map (make-sparse-keymap)))
    (set-keymap-parent map special-mode-map)
    (define-key map (kbd "t") #'soloist-panel-settings-toggle-auto-start)
    (define-key map (kbd "e") #'soloist-panel-settings-edit-field)
    (define-key map (kbd "c") #'soloist-panel-settings-toggle-cover)
    (define-key map (kbd "k") #'soloist-panel-open-keys)
    (define-key map (kbd "?") #'soloist-panel-open-keys)
    (define-key map (kbd "q") #'soloist-panel-close-settings)
    (define-key map (kbd "Q") #'soloist-panel-close-settings)
    (define-key map (kbd "RET") #'ignore)
    map)
  "Keymap for `soloist-panel-settings-mode'.")

(define-derived-mode soloist-panel-settings-mode special-mode "soloist-panel Settings"
  "Major mode for the soloist-panel settings menu."
  (setq-local soloist-panel--buffer-role 'settings)
  (setq-local truncate-lines nil)
  (setq-local cursor-type nil)
  (setq-local line-spacing 1)
  (setq-local display-line-numbers nil)
  (when (fboundp 'display-line-numbers-mode)
    (display-line-numbers-mode -1)))

(defvar soloist-panel-keys-mode-map
  (let ((map (make-sparse-keymap)))
    (set-keymap-parent map special-mode-map)
    (define-key map (kbd "n") #'soloist-panel-keys-next)
    (define-key map (kbd "p") #'soloist-panel-keys-previous)
    (define-key map (kbd "<down>") #'soloist-panel-keys-next)
    (define-key map (kbd "<up>") #'soloist-panel-keys-previous)
    (define-key map (kbd "C-n") #'soloist-panel-keys-next)
    (define-key map (kbd "C-p") #'soloist-panel-keys-previous)
    (define-key map (kbd "RET") #'soloist-panel-keys-rebind)
    (define-key map (kbd "SPC") #'soloist-panel-keys-rebind)
    (define-key map (kbd "e") #'soloist-panel-keys-rebind)
    (define-key map (kbd "d") #'soloist-panel-keys-reset-action)
    (define-key map (kbd "r") #'soloist-panel-keys-reset-all)
    (define-key map (kbd "q") #'soloist-panel-close-keys)
    (define-key map (kbd "Q") #'soloist-panel-close-keys)
    map)
  "Keymap for `soloist-panel-keys-mode'.")

(define-derived-mode soloist-panel-keys-mode special-mode "soloist-panel Keys"
  "Major mode for the keybindings and hint preview menu."
  (setq-local soloist-panel--buffer-role 'keys)
  (setq-local truncate-lines nil)
  (setq-local cursor-type 'box)
  (setq-local line-spacing 1)
  (setq-local display-line-numbers nil)
  (when (fboundp 'display-line-numbers-mode)
    (display-line-numbers-mode -1))
  (when (fboundp 'hl-line-mode)
    (ignore-errors (hl-line-mode 1))))

;;; Mode, entry points

(defvar soloist-panel-mode-map (make-sparse-keymap)
  "Keymap for `soloist-panel-mode'.")

(defun soloist-panel--install-keymap ()
  "Rebuild the panel keymap from the current key binding settings."
  (let ((map (make-sparse-keymap)))
    ;; Do not inherit `special-mode-map': its q/SPC/?/g/- bindings would
    ;; otherwise keep working after those actions are rebound elsewhere.
    (dolist (spec soloist-panel--key-specs)
      (let ((id (car spec))
            (command (nth 2 spec))
            (key (soloist-panel--effective-key (car spec))))
        (when (and key
                   (not (and (eq id 'cover-only)
                             (not soloist-panel--show-cover))))
          (let ((parsed (ignore-errors (kbd key))))
            (when parsed
              (define-key map parsed command))))))
    (dolist (alias soloist-panel--key-aliases)
      (let* ((id (car alias))
             (command (nth 2 (soloist-panel--key-spec id)))
             (parsed (ignore-errors (kbd (cdr alias)))))
        (when (and command parsed (not (lookup-key map parsed)))
          (define-key map parsed command))))
    ;; The controls are visual only; don't fall through to button handling.
    (define-key map (kbd "RET") #'ignore)
    (setq soloist-panel-mode-map map)
    (let ((buf (soloist-panel--panel-buffer)))
      (when (buffer-live-p buf)
        (with-current-buffer buf
          (use-local-map map))))))

(soloist-panel--install-keymap)

(define-derived-mode soloist-panel-mode special-mode "soloist-panel"
  "Major mode for the lightweight soloist-panel control panel."
  (setq-local soloist-panel--buffer-role 'panel)
  (setq-local truncate-lines nil)
  (setq-local cursor-type nil)
  (setq-local line-spacing 1)
  (setq-local display-line-numbers nil)
  (when (fboundp 'display-line-numbers-mode)
    (display-line-numbers-mode -1))
  (setq-local mode-line-process nil)
  (setq-local soloist-panel--bar-start nil)
  (setq-local soloist-panel--bar-end nil)
  (add-hook 'kill-buffer-hook #'soloist-panel--cleanup nil t))

;;;###autoload
(defun soloist-panel-open ()
  "Open the soloist-panel control panel.
The panel is found by role, not by buffer name, so its buffer can be
renamed freely.  Also register the MPRIS service
org.mpris.MediaPlayer2.spotify and connect to the player, starting it
with --ws when necessary.  On the first launch (when no config file
exists), open the settings menu after creating the panel."
  (interactive)
  (unless (featurep 'dbusbind)
    (user-error "Emacs is built without D-Bus support"))
  (let ((first-run (soloist-panel--load-config)))
    (soloist-panel--register-mpris)
    (let ((buf (or (soloist-panel--panel-buffer)
                    (generate-new-buffer soloist-panel--buffer-name))))
      (with-current-buffer buf
        (unless (derived-mode-p 'soloist-panel-mode)
          (soloist-panel-mode))
        ;; Keep the keymap current when the file is reloaded in a live session.
        (use-local-map soloist-panel-mode-map)
        (setq-local display-line-numbers nil)
        (when (fboundp 'display-line-numbers-mode)
          (display-line-numbers-mode -1))
        (setq soloist-panel--rendered-width nil))
      (switch-to-buffer buf)
      (delete-other-windows)
      (add-hook 'window-size-change-functions
                #'soloist-panel--window-size-change)
      (soloist-panel--start-timer)
      (with-current-buffer buf
        (soloist-panel--render)
        (goto-char (point-min))
        (set-window-start (selected-window) (point-min)))
      (setq soloist-panel--auto-start-allowed soloist-panel--auto-start)
      (soloist-panel--ensure-connection)
      (when first-run
        (soloist-panel-open-settings))))
  (soloist-panel--panel-buffer))

(defun soloist-panel-show ()
  "Show and select the player panel, raising its frame."
  (interactive)
  (let ((buf (soloist-panel--panel-buffer)))
    (unless (buffer-live-p buf)
      (soloist-panel-open)
      (setq buf (soloist-panel--panel-buffer)))
    (let ((win (get-buffer-window buf t)))
      (if win
          (progn
            (select-window win)
            (raise-frame (window-frame win)))
        (let ((win (selected-window)))
          (set-window-buffer win buf)
          (select-window win)
          (raise-frame (window-frame win)))))
    buf))

(provide 'soloist-panel)
;;; soloist-panel.el ends here
