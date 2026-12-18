require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe "recipe lists" do
  before :all do
    @server = ChefZero::Server.new(port: 8889.upto(9999), single_org: false)
    @server.start_background
    code, = request(:post, "/organizations", "name" => "org", "full_name" => "Org")
    expect(code).to eq "201"

    # A v1 upload: segments, with root files under root_files.
    code, = request(:put, "/organizations/org/cookbooks/apache/1.0.0", {
      "name" => "apache-1.0.0", "cookbook_name" => "apache", "version" => "1.0.0",
      "metadata" => { "name" => "apache", "version" => "1.0.0" },
      "recipes" => [file("default.rb", "recipes/default.rb"), file("mod_ssl.rb", "recipes/mod_ssl.rb")],
      "templates" => [file("default/apache2.conf.erb", "templates/default/apache2.conf.erb")],
      "attributes" => [file("default.rb", "attributes/default.rb")],
      "root_files" => [file("README.md", "README.md"), file("metadata.rb", "metadata.rb")]
    })
    expect(code).to eq "201"

    # A v2 upload, with a root file named without a segment.
    code, = request(:put, "/organizations/org/cookbooks/nginx/1.0.0", {
      "name" => "nginx-1.0.0", "cookbook_name" => "nginx", "version" => "1.0.0",
      "metadata" => { "name" => "nginx", "version" => "1.0.0" },
      "all_files" => [
        file("recipes/default.rb", "recipes/default.rb"),
        file("recipes/source.rb", "recipes/source.rb"),
        file("files/default/nginx.conf", "files/default/nginx.conf"),
        file("README.md", "README.md"),
      ]
    }, "2")
    expect(code).to eq "201"
  end
  after :all do
    @server.stop
  end

  def self.file(name, path)
    { "name" => name, "path" => path, "checksum" => "0123456789abcdef0123456789abcdef", "specificity" => "default" }
  end

  def file(name, path)
    self.class.file(name, path)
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

  expected = ["apache", "apache::mod_ssl", "nginx", "nginx::source"]

  it "GET /cookbooks/_recipes lists only the files in the recipes segment" do
    expect(request(:get, "/organizations/org/cookbooks/_recipes")).to eq ["200", expected]
  end

  it "GET /environments/_default/recipes lists only the files in the recipes segment" do
    expect(request(:get, "/organizations/org/environments/_default/recipes")).to eq ["200", expected]
  end
end
