require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe ChefZero::Endpoints::SearchEndpoint do
  before :all do
    @server = ChefZero::Server.new(port: 8889.upto(9999), single_org: false)
    @server.start_background
    code, = request(:post, "/organizations", "name" => "org", "full_name" => "Org")
    expect(code).to eq "201"
    (1..5).each do |i|
      code, = request(:post, "/organizations/org/nodes", "name" => "node#{i}")
      expect(code).to eq "201"
    end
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

  def search(params)
    code, body = request(:get, "/organizations/org/search/node?q=*:*&#{params}")
    expect(code).to eq "200"
    body
  end

  context "paging" do
    it "returns rows rows starting at start" do
      body = search("start=1&rows=2")
      expect(body["rows"].map { |r| r["name"] }).to eq %w{node2 node3}
      expect(body["start"]).to eq 1
      expect(body["total"]).to eq 5
    end

    it "returns the rest of the results when rows runs past the end" do
      body = search("start=4&rows=2")
      expect(body["rows"].map { |r| r["name"] }).to eq %w{node5}
    end

    it "returns no rows when start is past the end" do
      body = search("start=10&rows=2")
      expect(body["rows"]).to eq []
      expect(body["start"]).to eq 10
      expect(body["total"]).to eq 5
    end

    it "returns no rows when rows is 0" do
      expect(search("rows=0")["rows"]).to eq []
    end

    it "returns everything from start when rows is not given" do
      body = search("start=3")
      expect(body["rows"].map { |r| r["name"] }).to eq %w{node4 node5}
    end

    it "pages partial search results the same way" do
      code, body = request(:post, "/organizations/org/search/node?q=*:*&start=1&rows=2", "n" => ["name"])
      expect(code).to eq "200"
      expect(body["rows"].map { |r| r["data"]["n"] }).to eq %w{node2 node3}
      expect(body["total"]).to eq 5
    end
  end
end
