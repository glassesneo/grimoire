require "base64"
require "http/client"
require "json"
require "openssl"
require "uri"

module Iniad
  DEFAULT_BASE_URL = "https://edu-iot.iniad.org/api/v1"

  class UsageError < Exception
  end

  class RuntimeError < Exception
  end

  struct Locker
    include JSON::Serializable

    getter name : String
    getter floor : Int32
  end

  struct Sensor
    include JSON::Serializable

    getter room_num : String | Int64
    getter sensor_type : String
    getter value : Float64 | Int64 | Nil
  end

  struct ICCard
    include JSON::Serializable

    getter id : Int32
    getter uid : String
    getter comment : String
  end

  enum CommandKind
    Help
    LockerOpen
    LockerStatus
    RoomStatus
    ICCardStatus
    ICCardRegister
    ICCardDelete
  end

  record ParsedArgs,
    kind : CommandKind,
    json : Bool = false,
    room : String = "",
    uid : String = "",
    comment : String = ""

  USAGE = <<-TEXT
    Usage:
      iniad [--json] locker <open|status>
      iniad [--json] room status <room_number>
      iniad [--json] iccard <status|register <uid> <comment>|delete>
      iniad --help

    Environment:
      INIAD_ID_FILE        Path to file containing the INIAD user ID
      INIAD_PASSWORD_FILE  Path to file containing the INIAD password
      INIAD_BASE_URL       Override Edu-IoT API base URL (default: #{DEFAULT_BASE_URL})
    TEXT

  def self.parse_args(argv : Array(String)) : ParsedArgs
    json = false
    positional = [] of String
    double_dash = false

    argv.each do |arg|
      if double_dash
        positional << arg
        next
      end

      case arg
      when "--"
        double_dash = true
      when "-h", "--help"
        return ParsedArgs.new(CommandKind::Help)
      when "--json"
        json = true
      else
        if arg.starts_with?("-")
          raise UsageError.new("unknown option '#{arg}'")
        end
        positional << arg
      end
    end

    raise UsageError.new("missing command") if positional.empty?

    case positional[0]
    when "locker"
      action = positional[1]? || raise UsageError.new("expected 'iniad locker <open|status>'")
      expect_arity(positional, 2, "iniad locker #{action}")
      case action
      when "open"
        ParsedArgs.new(CommandKind::LockerOpen, json: json)
      when "status"
        ParsedArgs.new(CommandKind::LockerStatus, json: json)
      else
        raise UsageError.new("unknown locker command '#{action}' (expected 'open' or 'status')")
      end
    when "room"
      action = positional[1]? || raise UsageError.new("expected 'iniad room status <room_number>'")
      unless action == "status"
        raise UsageError.new("unknown room command '#{action}' (expected 'status')")
      end
      room = positional[2]?
      if room.nil? || room.empty?
        raise UsageError.new("expected room number: 'iniad room status <room_number>'")
      end
      expect_arity(positional, 3, "iniad room status <room_number>")
      ParsedArgs.new(CommandKind::RoomStatus, json: json, room: room)
    when "iccard"
      action = positional[1]? || raise UsageError.new("expected 'iniad iccard <status|register|delete>'")
      case action
      when "status"
        expect_arity(positional, 2, "iniad iccard status")
        ParsedArgs.new(CommandKind::ICCardStatus, json: json)
      when "register"
        uid = positional[2]?
        comment = positional[3]?
        if uid.nil? || uid.empty? || comment.nil?
          raise UsageError.new("expected 'iniad iccard register <uid> <comment>'")
        end
        expect_arity(positional, 4, "iniad iccard register <uid> <comment>")
        ParsedArgs.new(CommandKind::ICCardRegister, json: json, uid: uid, comment: comment)
      when "delete"
        expect_arity(positional, 2, "iniad iccard delete")
        ParsedArgs.new(CommandKind::ICCardDelete, json: json)
      else
        raise UsageError.new("unknown iccard command '#{action}' (expected 'status', 'register', or 'delete')")
      end
    else
      raise UsageError.new("unknown command '#{positional[0]}' (expected 'locker', 'room', or 'iccard')")
    end
  end

  private def self.expect_arity(positional : Array(String), expected : Int32, usage : String) : Nil
    if positional.size > expected
      raise UsageError.new("unexpected argument '#{positional[expected]}' for '#{usage}'")
    end
  end

  class Client
    def initialize(
      @base_url : String,
      user_id : String,
      password : String,
      @ca_file : String? = nil,
    )
      @auth_header = "Basic #{Base64.strict_encode("#{user_id}:#{password}")}"
    end

    def request(method : String, path : String, form : Hash(String, String)? = nil) : String
      uri = URI.parse("#{@base_url.rstrip('/')}#{path}")
      host = uri.host || raise RuntimeError.new("invalid API base URL '#{@base_url}'")

      tls = build_tls(uri)
      HTTP::Client.new(host, uri.port, tls: tls) do |http|
        http.connect_timeout = 5.seconds
        http.read_timeout = 10.seconds

        headers = HTTP::Headers{
          "Authorization" => @auth_header,
          "Accept"        => "application/json",
        }
        body : String? = nil
        if form
          headers["Content-Type"] = "application/x-www-form-urlencoded"
          body = URI::Params.encode(form)
        elsif method == "POST"
          body = ""
        end

        target = uri.request_target
        response = http.exec(method, target, headers: headers, body: body)
        unless response.success?
          raise_api_error(response)
        end
        response.body
      end
    rescue error : RuntimeError
      raise error
    rescue error : IO::Error | Socket::Error | OpenSSL::Error
      raise RuntimeError.new("connection to #{@base_url} failed: #{error.message}")
    end

    private def build_tls(uri : URI) : OpenSSL::SSL::Context::Client?
      return nil unless uri.scheme == "https"

      ctx = OpenSSL::SSL::Context::Client.new
      ca = @ca_file
      if ca && !ca.empty? && File.file?(ca)
        ctx.ca_certificates = ca
      elsif ENV["SSL_CERT_FILE"]?.nil? && ENV["SSL_CERT_DIR"]?.nil? && File.file?("/etc/ssl/cert.pem")
        ctx.ca_certificates = "/etc/ssl/cert.pem"
      end
      ctx
    end

    private def raise_api_error(response : HTTP::Client::Response) : NoReturn
      detail = extract_error_detail(response.body) || response.status_message || "HTTP #{response.status_code}"
      case response.status_code
      when 401
        raise RuntimeError.new("authentication failed (HTTP 401): #{detail}")
      when 503
        raise RuntimeError.new("service unavailable (HTTP 503): #{detail} (requires INIAD campus Wi-Fi or rate limit reached)")
      else
        raise RuntimeError.new("request failed (HTTP #{response.status_code}): #{detail}")
      end
    end

    private def extract_error_detail(body : String) : String?
      return nil if body.blank?
      parsed = JSON.parse(body)
      if obj = parsed.as_h?
        if desc = obj["description"]?.try(&.as_s?)
          return desc unless desc.empty?
        end
        if msg = obj["message"]?.try(&.as_s?)
          return msg unless msg.empty?
        end
      end
      body.strip
    rescue JSON::ParseException
      body.strip
    end
  end

  def self.read_secret(env : Hash(String, String), var : String) : String
    path = env[var]?
    if path.nil? || path.empty?
      raise RuntimeError.new("#{var} is not set")
    end
    unless File.file?(path)
      raise RuntimeError.new("credentials file not found at #{path} (activate nix-secrets first)")
    end
    value = File.read(path).rstrip("\r\n")
    if value.empty?
      raise RuntimeError.new("credentials file at #{path} is empty")
    end
    value
  rescue error : File::Error
    raise RuntimeError.new("failed to read credentials at #{path}: #{error.message}")
  end

  def self.sensor_unit(sensor_type : String) : String
    case sensor_type
    when "temperature" then " °C"
    when "humidity"    then " %"
    when "illuminance" then " lux"
    when "airpressure" then " hPa"
    else                    ""
    end
  end

  def self.format_json(raw : String) : String
    return "{}" if raw.blank?
    JSON.parse(raw).to_json
  end

  def self.run(
    argv : Array(String),
    env : Hash(String, String),
    stdout : IO,
    stderr : IO,
  ) : Int32
    parsed = parse_args(argv)
    if parsed.kind.help?
      stdout.puts USAGE
      return 0
    end

    user_id = read_secret(env, "INIAD_ID_FILE")
    password = read_secret(env, "INIAD_PASSWORD_FILE")
    base_url = env["INIAD_BASE_URL"]?.presence || DEFAULT_BASE_URL
    client = Client.new(base_url, user_id, password, ca_file: env["SSL_CERT_FILE"]?)

    case parsed.kind
    when CommandKind::LockerOpen
      body = client.request("POST", "/locker/open")
      if parsed.json
        stdout.puts format_json(body)
      else
        locker = Locker.from_json(body)
        stdout.puts "Opened locker #{locker.name} (#{locker.floor}F)"
      end
    when CommandKind::LockerStatus
      body = client.request("GET", "/locker")
      if parsed.json
        stdout.puts format_json(body)
      else
        locker = Locker.from_json(body)
        stdout.puts "Locker #{locker.name} (#{locker.floor}F)"
      end
    when CommandKind::RoomStatus
      encoded_room = URI.encode_path_segment(parsed.room)
      body = client.request("GET", "/sensors/#{encoded_room}")
      if parsed.json
        stdout.puts format_json(body)
      else
        sensors = Array(Sensor).from_json(body)
        if sensors.empty?
          stdout.puts "Room #{parsed.room}: no sensor data"
        else
          sensors.each do |sensor|
            val = sensor.value
            rendered = val.nil? ? "N/A" : "#{val}#{sensor_unit(sensor.sensor_type)}"
            stdout.puts "#{sensor.sensor_type}: #{rendered}"
          end
        end
      end
    when CommandKind::ICCardStatus
      body = client.request("GET", "/iccards")
      if parsed.json
        stdout.puts format_json(body)
      else
        cards = Array(ICCard).from_json(body)
        if cards.empty?
          stdout.puts "No IC cards registered"
        else
          cards.each do |card|
            suffix = card.comment.empty? ? "" : "  #{card.comment}"
            stdout.puts "[#{card.id}] #{card.uid}#{suffix}"
          end
        end
      end
    when CommandKind::ICCardRegister
      body = client.request("POST", "/iccards", {"uid" => parsed.uid, "comment" => parsed.comment})
      if parsed.json
        stdout.puts format_json(body)
      else
        card = ICCard.from_json(body)
        suffix = card.comment.empty? ? "" : " (#{card.comment})"
        stdout.puts "Registered IC card [#{card.id}] #{card.uid}#{suffix}"
      end
    when CommandKind::ICCardDelete
      body = client.request("DELETE", "/iccards")
      if parsed.json
        stdout.puts format_json(body)
      else
        stdout.puts "Deleted registered IC card"
      end
    end

    0
  rescue error : UsageError
    stderr.puts "iniad: #{error.message} (see 'iniad --help')"
    2
  rescue error : JSON::ParseException
    stderr.puts "iniad: unexpected API response: #{error.message}"
    1
  rescue error : RuntimeError
    stderr.puts "iniad: #{error.message}"
    1
  end
end
