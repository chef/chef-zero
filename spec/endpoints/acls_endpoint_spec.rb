require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe ChefZero::Endpoints::AclsEndpoint do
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

  let(:suffix) { rand(1 << 32).to_s(16) }
  let(:node) { "node-#{suffix}" }
  let(:client) { "client-#{suffix}" }
  let(:acl) { "/organizations/org/nodes/#{node}/_acl" }

  before :each do
    expect(request(:post, "/organizations/org/nodes", "name" => node)[0]).to eq "201"
    expect(request(:post, "/organizations/org/clients", "name" => client)[0]).to eq "201"
  end

  context "GET _acl?detail=granular after a PUT with a flat actors list" do
    before :each do
      code, = request(:put, "#{acl}/read", "read" => { "actors" => ["pivotal", client], "groups" => ["admins"] })
      expect(code).to eq "200"
    end

    it "splits the actors into users and clients" do
      code, body = request(:get, "#{acl}?detail=granular")
      expect(code).to eq "200"
      expect(body["read"]).to eq(
        "actors" => [],
        "users" => ["pivotal"],
        "clients" => [client],
        "groups" => ["admins"]
      )
    end

    it "still lists them as actors without detail=granular" do
      body = request(:get, acl)[1]
      expect(body["read"]["actors"]).to contain_exactly("pivotal", client)
      expect(body["read"]).not_to have_key("users")
      expect(body["read"]).not_to have_key("clients")
    end
  end

  it "splits flat actors on /users/NAME/_acl into users" do
    code, = request(:put, "/users/pivotal/_acl/read", "read" => { "actors" => ["pivotal"], "groups" => [] })
    expect(code).to eq "200"
    body = request(:get, "/users/pivotal/_acl?detail=granular")[1]
    expect(body["read"]).to eq("actors" => [], "users" => ["pivotal"], "clients" => [], "groups" => [])
  end
end
