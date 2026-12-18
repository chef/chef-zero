require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe ChefZero::Endpoints::ContainersEndpoint do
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

  let(:name) { "container-#{rand(1 << 32).to_s(16)}" }
  let(:uri) { "#{@server.url}/organizations/org/containers/#{name}" }

  {
    "without a containerpath" => {},
    "with containerpath /" => { "containerpath" => "/" },
    "with containerpath set to its name" => :name,
    "with a nested containerpath" => { "containerpath" => "a/b" },
  }.each do |desc, extra|
    it "POST /organizations/ORG/containers #{desc} returns the container's uri" do
      extra = { "containerpath" => name } if extra == :name
      code, body = request(:post, "/organizations/org/containers", { "containername" => name }.merge(extra))
      expect(code).to eq "201"
      expect(body).to eq("uri" => uri)
      expect(request(:get, "/organizations/org/containers/#{name}")).to eq ["200", { "containername" => name, "containerpath" => name }]
    end
  end
end
