require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe "renaming with PUT" do
  before :all do
    @server = ChefZero::Server.new(port: 8889.upto(9999), single_org: false)
    @server.start_background
    code, = request(:post, "/organizations", { "name" => "org", "full_name" => "Org" })
    expect(code).to eq "201"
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
    [response.code, JSON.parse(response.body), response]
  end

  it "answers 201 with the new client's Location" do
    expect(request(:post, "/organizations/org/clients", { "name" => "old-client" })[0]).to eq "201"
    code, body, response = request(:put, "/organizations/org/clients/old-client", { "name" => "new-client" })
    expect(code).to eq "201"
    expect(body["name"]).to eq "new-client"
    expect(response["Location"]).to eq "#{@server.url}/organizations/org/clients/new-client"
  end

  it "answers 201 with the new user's Location" do
    user = { "username" => "old-user", "display_name" => "User", "email" => "user@example.com", "password" => "secret" }
    expect(request(:post, "/users", user)[0]).to eq "201"
    code, body, response = request(:put, "/users/old-user", user.merge("username" => "new-user"))
    expect(code).to eq "201"
    expect(body["uri"]).to eq "#{@server.url}/users/new-user"
    expect(response["Location"]).to eq "#{@server.url}/users/new-user"
  end

  it "does not send a Location when the name is unchanged" do
    expect(request(:post, "/organizations/org/clients", { "name" => "same-client" })[0]).to eq "201"
    code, _, response = request(:put, "/organizations/org/clients/same-client", { "name" => "same-client", "validator" => true })
    expect(code).to eq "200"
    expect(response["Location"]).to be_nil
  end
end
