require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe "PUT with a name that does not match the URL" do
  before :all do
    @server = ChefZero::Server.new(port: 8889.upto(9999), single_org: false)
    @server.start_background
    code, = request(:post, "/organizations", "name" => "org", "full_name" => "Org")
    expect(code).to eq "201"
    code, = request(:post, "/organizations/org/data", "name" => "bag")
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

  let(:name) { "obj#{rand(1 << 32).to_s(16)}" }
  let(:other) { "#{name}other" }

  {
    "node" => [ "/organizations/org/nodes", "name", "Node name mismatch." ],
    "role" => [ "/organizations/org/roles", "name", "Role name mismatch." ],
    "data bag item" => [ "/organizations/org/data/bag", "id", "DataBagItem name mismatch." ],
  }.each do |type, (root, key, message)|
    context "for a #{type}" do
      it "is rejected with 400 and leaves the object in place" do
        code, = request(:post, root, key => name)
        expect(code).to eq "201"

        expect(request(:put, "#{root}/#{name}", key => other)).to eq [ "400", { "error" => [ message ] } ]
        expect(request(:get, "#{root}/#{name}")[0]).to eq "200"
        expect(request(:get, "#{root}/#{other}")[0]).to eq "404"
      end

      it "is rejected with 400 when the object does not exist" do
        expect(request(:put, "#{root}/#{name}", key => other)).to eq [ "400", { "error" => [ message ] } ]
      end

      it "still accepts a body whose name matches the URL" do
        code, = request(:post, root, key => name)
        expect(code).to eq "201"
        expect(request(:put, "#{root}/#{name}", key => name)[0]).to eq "200"
      end
    end
  end

  it "rejects a wrapped data bag item whose raw_data id does not match the URL" do
    code, = request(:post, "/organizations/org/data/bag", "id" => name)
    expect(code).to eq "201"
    body = { "json_class" => "Chef::DataBagItem", "raw_data" => { "id" => other } }
    expect(request(:put, "/organizations/org/data/bag/#{name}", body)).to eq [ "400", { "error" => [ "DataBagItem name mismatch." ] } ]
    expect(request(:get, "/organizations/org/data/bag/#{other}")[0]).to eq "404"
  end

  it "still renames an environment" do
    code, = request(:post, "/organizations/org/environments", "name" => name)
    expect(code).to eq "201"
    expect(request(:put, "/organizations/org/environments/#{name}", "name" => other)[0]).to eq "201"
    expect(request(:get, "/organizations/org/environments/#{other}")[0]).to eq "200"
  end
end
