require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe "organization user associations" do
  before :all do
    @server = ChefZero::Server.new(port: 8889.upto(9999), single_org: false)
    @server.start_background
    code, = request(:post, "/organizations", "name" => "org", "full_name" => "Org")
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
    [response.code, response.body.to_s.empty? ? nil : JSON.parse(response.body)]
  end

  let(:ghost) { "ghost-#{rand(1 << 32).to_s(16)}" }

  it "POST /organizations/ORG/users returns 404 for a user that does not exist" do
    code, body = request(:post, "/organizations/org/users", "username" => ghost)
    expect(code).to eq "404"
    expect(Array(body["error"])).to eq ["Could not find user #{ghost}"]
    expect(request(:get, "/organizations/org/users")[1]).to eq []
    expect(request(:get, "/organizations/org/groups/users")[1]["users"]).not_to include(ghost)
  end

  it "POST /organizations/ORG/association_requests returns 404 for a user that does not exist" do
    code, body = request(:post, "/organizations/org/association_requests", "user" => ghost)
    expect(code).to eq "404"
    expect(Array(body["error"])).to eq ["Could not find user #{ghost}"]
    expect(request(:get, "/organizations/org/association_requests")[1]).to eq []
  end
end
