require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe ChefZero::Endpoints::EnvironmentNodesEndpoint do
  before :all do
    @server = ChefZero::Server.new(port: 8889.upto(9999), single_org: false)
    @server.start_background
    code, = request(:post, "/organizations", "name" => "org", "full_name" => "Org")
    expect(code).to eq "201"
    code, = request(:post, "/organizations/org/environments", "name" => "prod")
    expect(code).to eq "201"
    code, = request(:post, "/organizations/org/nodes", "name" => "implicit")
    expect(code).to eq "201"
    code, = request(:post, "/organizations/org/nodes", "name" => "explicit", "chef_environment" => "_default")
    expect(code).to eq "201"
    code, = request(:post, "/organizations/org/nodes", "name" => "prod-node", "chef_environment" => "prod")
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

  it "lists nodes created without chef_environment under _default" do
    code, body = request(:get, "/organizations/org/environments/_default/nodes")
    expect(code).to eq "200"
    expect(body.keys).to contain_exactly("implicit", "explicit")
  end

  it "lists only the environment's nodes for other environments" do
    code, body = request(:get, "/organizations/org/environments/prod/nodes")
    expect(code).to eq "200"
    expect(body.keys).to eq [ "prod-node" ]
  end
end
