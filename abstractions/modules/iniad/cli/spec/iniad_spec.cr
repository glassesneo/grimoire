require "file_utils"
require "http/server"
require "spec"
require "../iniad"

private record CapturedRequest,
  method : String,
  resource : String,
  auth : String?,
  content_type : String?,
  body : String

private def with_credentials(id : String = "s1f10240000\n", password : String = "p@ss:word\r\n", &)
  dir = File.tempname("iniad-spec-")
  Dir.mkdir_p(dir)
  begin
    id_path = File.join(dir, "id")
    pw_path = File.join(dir, "pw")
    File.write(id_path, id)
    File.write(pw_path, password)
    yield({"INIAD_ID_FILE" => id_path, "INIAD_PASSWORD_FILE" => pw_path}, dir)
  ensure
    FileUtils.rm_rf(dir)
  end
end

private def with_mock_api(handler : HTTP::Server::Context -> _, &)
  requests = Channel(CapturedRequest).new(16)
  server = HTTP::Server.new do |ctx|
    body = ctx.request.body.try(&.gets_to_end) || ""
    requests.send(CapturedRequest.new(
      method: ctx.request.method,
      resource: ctx.request.resource,
      auth: ctx.request.headers["Authorization"]?,
      content_type: ctx.request.headers["Content-Type"]?,
      body: body,
    ))
    handler.call(ctx)
  end
  address = server.bind_tcp("127.0.0.1", 0)
  spawn { server.listen }
  begin
    yield "http://127.0.0.1:#{address.port}/api/v1", requests
  ensure
    server.close
  end
end

private def invoke(argv : Array(String), env : Hash(String, String))
  stdout = IO::Memory.new
  stderr = IO::Memory.new
  code = Iniad.run(argv, env, stdout, stderr)
  {code, stdout.to_s, stderr.to_s}
end

describe Iniad do
  it "prints usage on --help without requiring credentials" do
    code, out_str, err_str = invoke(["--help"], {} of String => String)
    code.should eq(0)
    out_str.should contain("iniad [--json] locker <open|status>")
    err_str.should be_empty
  end

  it "rejects invalid arguments with exit status 2 before reading credentials" do
    [
      [] of String,
      ["unknown"],
      ["locker"],
      ["locker", "close"],
      ["locker", "open", "extra"],
      ["room", "status"],
      ["iccard", "register", "0114A5"],
      ["--unknown"],
    ].each do |argv|
      code, _, err_str = invoke(argv, {} of String => String)
      code.should eq(2)
      err_str.should contain("see 'iniad --help'")
    end
  end

  it "fails cleanly when secret files are missing or empty" do
    code, _, err_str = invoke(["locker", "open"], {
      "INIAD_ID_FILE"       => "/nonexistent/iniad-id",
      "INIAD_PASSWORD_FILE" => "/nonexistent/iniad-password",
    })
    code.should eq(1)
    err_str.should contain("credentials file not found")

    with_credentials(id: "\n", password: "secret") do |env, _|
      empty_code, _, empty_err = invoke(["locker", "status"], env)
      empty_code.should eq(1)
      empty_err.should contain("is empty")
    end
  end

  it "opens and queries locker with strict single-line Basic auth" do
    long_pw = "very-long-password-that-exceeds-forty-five-bytes-for-base64-wrapping!"
    expected_auth = "Basic #{Base64.strict_encode("s1f10240000:#{long_pw}")}"

    with_credentials(id: "s1f10240000\r\n", password: "#{long_pw}\n") do |creds, _|
      with_mock_api(->(ctx : HTTP::Server::Context) {
        ctx.response.content_type = "application/json"
        ctx.response.print(%({"name":"326605","floor":3}))
      }) do |base_url, requests|
        env = creds.merge({"INIAD_BASE_URL" => base_url})

        code, out_str, err_str = invoke(["locker", "open"], env)
        code.should eq(0)
        err_str.should be_empty
        out_str.should eq("Opened locker 326605 (3F)\n")

        req = requests.receive
        req.method.should eq("POST")
        req.resource.should eq("/api/v1/locker/open")
        req.auth.should eq(expected_auth)
        req.body.should eq("")

        status_code, status_out, _ = invoke(["locker", "status", "--json"], env)
        status_code.should eq(0)
        JSON.parse(status_out).should eq(JSON.parse(%({"name":"326605","floor":3})))

        status_req = requests.receive
        status_req.method.should eq("GET")
        status_req.resource.should eq("/api/v1/locker")
      end
    end
  end

  it "queries room sensors and renders units and null readings" do
    with_credentials do |creds, _|
      with_mock_api(->(ctx : HTTP::Server::Context) {
        ctx.response.content_type = "application/json"
        ctx.response.print(%([
          {"room_num":"3201","sensor_type":"temperature","value":25.5},
          {"room_num":3201,"sensor_type":"humidity","value":48},
          {"room_num":"3201","sensor_type":"illuminance","value":null},
          {"room_num":"3201","sensor_type":"airpressure","value":1012.3}
        ]))
      }) do |base_url, requests|
        env = creds.merge({"INIAD_BASE_URL" => base_url})
        code, out_str, _ = invoke(["room", "status", "3201"], env)
        code.should eq(0)
        out_str.should eq(
          "temperature: 25.5 °C\n" \
          "humidity: 48 %\n" \
          "illuminance: N/A\n" \
          "airpressure: 1012.3 hPa\n"
        )

        req = requests.receive
        req.method.should eq("GET")
        req.resource.should eq("/api/v1/sensors/3201")
      end
    end
  end

  it "manages IC cards with URL-encoded form payload and handles empty DELETE responses" do
    with_credentials do |creds, _|
      step = 0
      with_mock_api(->(ctx : HTTP::Server::Context) {
        step += 1
        case step
        when 1
          ctx.response.content_type = "application/json"
          ctx.response.print(%({"id":1,"uid":"0114A5B2C3D4E5F6","comment":"main & sub=card"}))
        when 2
          ctx.response.content_type = "application/json"
          ctx.response.print(%([{"id":1,"uid":"0114A5B2C3D4E5F6","comment":"main & sub=card"}]))
        when 3
          ctx.response.status = HTTP::Status::NO_CONTENT
        when 4
          ctx.response.status = HTTP::Status::NO_CONTENT
        end
      }) do |base_url, requests|
        env = creds.merge({"INIAD_BASE_URL" => base_url})

        reg_code, reg_out, _ = invoke(["iccard", "register", "0114A5B2C3D4E5F6", "main & sub=card"], env)
        reg_code.should eq(0)
        reg_out.should eq("Registered IC card [1] 0114A5B2C3D4E5F6 (main & sub=card)\n")

        reg_req = requests.receive
        reg_req.method.should eq("POST")
        reg_req.resource.should eq("/api/v1/iccards")
        reg_req.content_type.should eq("application/x-www-form-urlencoded")
        URI::Params.parse(reg_req.body).to_h.should eq({
          "uid"     => "0114A5B2C3D4E5F6",
          "comment" => "main & sub=card",
        })

        list_code, list_out, _ = invoke(["iccard", "status"], env)
        list_code.should eq(0)
        list_out.should eq("[1] 0114A5B2C3D4E5F6  main & sub=card\n")
        requests.receive.method.should eq("GET")

        del_code, del_out, _ = invoke(["iccard", "delete"], env)
        del_code.should eq(0)
        del_out.should eq("Deleted registered IC card\n")
        requests.receive.method.should eq("DELETE")

        del_json_code, del_json_out, _ = invoke(["--json", "iccard", "delete"], env)
        del_json_code.should eq(0)
        del_json_out.should eq("{}\n")
        requests.receive.method.should eq("DELETE")
      end
    end
  end

  it "surfaces Edu-IoT error descriptions and off-campus 503 hint" do
    with_credentials do |creds, _|
      with_mock_api(->(ctx : HTTP::Server::Context) {
        ctx.response.status = HTTP::Status::SERVICE_UNAVAILABLE
        ctx.response.content_type = "application/json"
        ctx.response.print(%({"status":"error","description":"Access allowed from INIAD network only"}))
      }) do |base_url, _|
        env = creds.merge({"INIAD_BASE_URL" => base_url})
        code, _, err_str = invoke(["locker", "open"], env)
        code.should eq(1)
        err_str.should contain("Access allowed from INIAD network only")
        err_str.should contain("campus Wi-Fi")
      end
    end
  end
end
