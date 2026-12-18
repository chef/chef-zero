require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe "GET /organizations/ORG/users/NAME" do
  before :all do
    @server = ChefZero::Server.new(port: 8889.upto(9999), single_org: false)
    @server.start_background
    expect(request(:post, "/organizations", "name" => "org", "full_name" => "Org")[0]).to eq "201"
    expect(request(:post, "/users", "username" => "member", "display_name" => "Member",
      "email" => "member@example.com", "password" => "secret")[0]).to eq "201"
    expect(request(:post, "/organizations/org/users", "username" => "member")[0]).to eq "201"
  end
  after :all do
    @server.stop
  end

  def request(method, path, body = nil, version = "1")
    uri = URI(@server.url)
    req = Net::HTTP.const_get(method.capitalize).new(path,
      "Accept" => "application/json",
      "Content-Type" => "application/json",
      "X-Ops-Server-API-Version" => version)
    req.body = JSON.generate(body) if body
    response = Net::HTTP.new(uri.host, uri.port).request(req)
    [response.code, response.body.to_s.empty? ? nil : JSON.parse(response.body)]
  end

  it "has no public_key under API v1, like GET /users/NAME" do
    code, body = request(:get, "/organizations/org/users/member")
    expect(code).to eq "200"
    expect(body).not_to have_key("public_key")
    expect(body).to eq request(:get, "/users/member")[1]
  end

  it "keeps public_key under API v0" do
    code, body = request(:get, "/organizations/org/users/member", nil, "0")
    expect(code).to eq "200"
    expect(body).to have_key("public_key")
  end
end
