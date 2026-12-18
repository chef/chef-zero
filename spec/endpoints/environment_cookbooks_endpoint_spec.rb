require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe ChefZero::Endpoints::EnvironmentCookbooksEndpoint do
  before :all do
    @server = ChefZero::Server.new(port: 8889.upto(9999), single_org: false)
    @server.start_background
    code, = request(:post, "/organizations", "name" => "org", "full_name" => "Org")
    expect(code).to eq "201"
    { "apache" => %w{1.0.0 2.0.0}, "nginx" => %w{1.0.0} }.each do |name, versions|
      versions.each do |version|
        body = { "name" => "#{name}-#{version}", "cookbook_name" => name, "version" => version,
                 "metadata" => { "name" => name, "version" => version } }
        code, = request(:put, "/organizations/org/cookbooks/#{name}/#{version}", body)
        expect(code).to eq "201"
      end
    end
    { "no_nginx" => { "nginx" => "> 5.0.0" }, "nothing" => { "nginx" => "> 5.0.0", "apache" => "> 5.0.0" } }.each do |name, constraints|
      code, = request(:post, "/organizations/org/environments", "name" => name, "cookbook_versions" => constraints)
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

  def versions(env, query = "")
    code, body = request(:get, "/organizations/org/environments/#{env}/cookbooks#{query}")
    expect(code).to eq "200"
    body.transform_values { |cookbook| cookbook["versions"].map { |v| v["version"] } }
  end

  ["", "?num_versions=all", "?num_versions=0"].each do |query|
    it "leaves out a cookbook the environment filters out completely (#{query.empty? ? "default" : query})" do
      expect(versions("no_nginx", query).keys).to eq ["apache"]
    end
  end

  it "lists every cookbook with no versions when the environment filters out everything" do
    expect(versions("nothing")).to eq("apache" => [], "nginx" => [])
  end

  it "still lists a single filtered-out cookbook with no versions" do
    code, body = request(:get, "/organizations/org/environments/no_nginx/cookbooks/nginx")
    expect(code).to eq "200"
    expect(body["nginx"]["versions"]).to eq []
  end
end
