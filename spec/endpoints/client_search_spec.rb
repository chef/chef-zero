require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe "client search" do
  before :all do
    @server = ChefZero::Server.new(port: 8889.upto(9999), single_org: false)
    @server.start_background
    code, = request(:post, "/organizations", { "name" => "org", "full_name" => "Org" })
    expect(code).to eq "201"
  end
  after :all do
    @server.stop
  end

  def request(method, path, body = nil, api_version = "1")
    uri = URI(@server.url)
    req = Net::HTTP.const_get(method.capitalize).new(path,
      "Accept" => "application/json",
      "Content-Type" => "application/json",
      "X-Ops-Server-API-Version" => api_version)
    req.body = JSON.generate(body) if body
    response = Net::HTTP.new(uri.host, uri.port).request(req)
    [response.code, response.body.to_s.empty? ? nil : JSON.parse(response.body)]
  end

  let(:path) { "/organizations/org/search/client?q=name:org-validator" }

  it "leaves public_key out of API v1 results, like GET /clients/NAME" do
    _, client = request(:get, "/organizations/org/clients/org-validator")
    expect(client).not_to have_key("public_key")

    code, body = request(:get, path)
    expect(code).to eq "200"
    expect(body["rows"].size).to eq 1
    expect(body["rows"].first).not_to have_key("public_key")
    expect(body["rows"].first["name"]).to eq "org-validator"
  end

  it "returns null for public_key in API v1 partial search" do
    code, body = request(:post, path, { "k" => ["public_key"], "n" => ["name"] })
    expect(code).to eq "200"
    expect(body["rows"].first["data"]).to eq("k" => nil, "n" => "org-validator")
  end

  it "includes public_key in API v0 results" do
    code, body = request(:get, path, nil, "0")
    expect(code).to eq "200"
    expect(body["rows"].first["public_key"]).to start_with("-----BEGIN PUBLIC KEY-----")
  end
end
