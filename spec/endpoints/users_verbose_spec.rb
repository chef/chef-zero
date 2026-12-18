require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe ChefZero::Endpoints::ActorsEndpoint do
  before :all do
    @server = ChefZero::Server.new(port: 8889.upto(9999), single_org: false)
    @server.start_background
  end
  after :all do
    @server.stop
  end

  def request(method, path, body = nil)
    uri = URI(@server.url)
    req = Net::HTTP.const_get(method.capitalize).new(path,
      "Accept" => "application/json",
      "Content-Type" => "application/json",
      "X-Ops-Server-API-Version" => "1")
    req.body = JSON.generate(body) if body
    response = Net::HTTP.new(uri.host, uri.port).request(req)
    [response.code, JSON.parse(response.body)]
  end

  context "GET /users?verbose=true" do
    it "returns only the email and name fields of each user" do
      code, = request(:post, "/users", "username" => "verbose-user", "display_name" => "Verbose User",
        "email" => "verbose@example.com", "first_name" => "Verbose", "password" => "secret",
        "create_key" => true)
      expect(code).to eq "201"

      code, body = request(:get, "/users?verbose=true")
      expect(code).to eq "200"
      expect(body["verbose-user"]).to eq(
        "email" => "verbose@example.com",
        "first_name" => "Verbose",
        "last_name" => "",
        "display_name" => "Verbose User"
      )
    end
  end
end
