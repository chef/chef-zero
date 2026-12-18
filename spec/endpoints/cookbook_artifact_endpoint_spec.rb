require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe ChefZero::Endpoints::CookbookArtifactEndpoint do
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

  it "GET /cookbook_artifacts/NAME links each identifier at /cookbook_artifacts/NAME/IDENTIFIER" do
    name = "artifact-#{rand(1 << 32).to_s(16)}"
    identifier = "1111111111111111111111111111111111111111"
    body = {
      "name" => name,
      "cookbook_name" => name,
      "identifier" => identifier,
      "version" => "1.0.0",
      "metadata" => { "name" => name, "version" => "1.0.0" },
    }
    code, = request(:put, "/organizations/org/cookbook_artifacts/#{name}/#{identifier}", body)
    expect(code).to eq "201"

    expected_url = "#{@server.url}/organizations/org/cookbook_artifacts/#{name}/#{identifier}"
    code, body = request(:get, "/organizations/org/cookbook_artifacts/#{name}")
    expect(code).to eq "200"
    expect(body[name]["versions"]).to eq([{ "url" => expected_url, "identifier" => identifier }])

    # Same URL as the list of all artifacts gives, and it resolves.
    _, all = request(:get, "/organizations/org/cookbook_artifacts")
    expect(all[name]["versions"]).to eq(body[name]["versions"])
    code, = request(:get, URI(expected_url).path)
    expect(code).to eq "200"
  end
end
