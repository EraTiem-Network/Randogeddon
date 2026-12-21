defmodule Randogeddon.Tracker.Config.Mail do
  @moduledoc """
  The SMTP server the mails go out through (TrackerConfig.kt's `MailConfig`); without a `host` they are only written
  to the log. `address`: where to connect instead (its internal address), the certificate still checked against
  `host`. `security`: STARTTLS on a plain connection (587), TLS from the start (465), or none (a local test server).
  """

  @derive {Inspect, except: [:password]}
  defstruct host: "", address: "", port: 587, security: :starttls, user: "", password: "", from: ""

  @type security :: :starttls | :tls | :none

  @type t :: %__MODULE__{
          host: String.t(),
          address: String.t(),
          port: integer(),
          security: security(),
          user: String.t(),
          password: String.t(),
          from: String.t()
        }
end
