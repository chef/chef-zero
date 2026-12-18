require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe "partial search" do
  before :all do
    @server = ChefZero::Server.new(port: 8889.upto(9999), single_org: false)
    @server.start_background
    code, = request(:post, "/organizations", "name" => "org", "full_name" => "Org")
    expect(code).to eq "201"
    code, = request(:post, "/organizations/org/nodes",
      "name" => "node1",
      "normal" => { "tags" => %w{t1}, "flag" => true, "idx" => 1, "nothing" => nil },
      "automatic" => { "platform" => "ubuntu", "languages" => { "ruby" => { "version" => "3.4" } } })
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

  def partial(paths)
    code, body = request(:post, "/organizations/org/search/node?q=name:node1", paths)
    expect(code).to eq "200"
    expect(body["rows"].size).to eq 1
    body["rows"].first["data"]
  end

  it "extracts nested values" do
    expect(partial("v" => %w{languages ruby version}, "p" => %w{platform})).to eq("v" => "3.4", "p" => "ubuntu")
  end

  it "returns null for a missing key or an empty path" do
    expect(partial("m" => %w{missing key}, "e" => [])).to eq("m" => nil, "e" => nil)
  end

  it "returns null when the path goes through an array" do
    expect(partial("t" => %w{tags 0})).to eq("t" => nil)
  end

  it "returns null when the path goes through a null value" do
    expect(partial("n" => %w{nothing x})).to eq("n" => nil)
  end

  it "reports an error value when the path goes through a scalar" do
    expect(partial("s" => %w{platform u}, "b" => %w{flag x}, "i" => %w{idx x})).to eq(
      "s" => "ERROR - Attribute does not exist",
      "b" => "ERROR - Attribute does not exist",
      "i" => "ERROR - Attribute does not exist"
    )
  end
end
