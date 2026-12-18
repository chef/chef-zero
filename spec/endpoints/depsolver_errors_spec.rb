require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe "POST /environments/ENV/cookbook_versions errors" do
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

  def upload(name, version, dependencies = {})
    body = {
      "name" => "#{name}-#{version}",
      "cookbook_name" => name,
      "version" => version,
      "metadata" => { "name" => name, "version" => version, "dependencies" => dependencies },
    }
    code, = request(:put, "/organizations/org/cookbooks/#{name}/#{version}", body)
    expect(code).to eq "201"
  end

  def solve(*run_list)
    request(:post, "/organizations/org/environments/_default/cookbook_versions", "run_list" => run_list)
  end

  it "does not report a missing dependency from an earlier request" do
    upload("needs_ghost", "1.0.0", "ghost" => ">= 0.0.0")
    upload("base", "1.0.0")
    upload("needs_new_base", "1.0.0", "base" => ">= 2.0.0")

    code, body = solve("needs_ghost")
    expect(code).to eq "412"
    expect(body.to_json).to include("ghost")

    code, body = solve("needs_new_base")
    expect(code).to eq "412"
    expect(body.to_json).not_to include("ghost")
    expect(body.to_json).to include("base")
  end
end
