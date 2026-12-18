require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe "cookbook segment file names in API v0 and v1" do
  before :all do
    @server = ChefZero::Server.new(port: 8889.upto(9999), single_org: false)
    @server.start_background
    code, = request(:post, "/organizations", "name" => "org", "full_name" => "Org")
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

  let(:name) { "segments-#{rand(1 << 32).to_s(16)}" }
  let(:checksum) { "0123456789abcdef0123456789abcdef" }

  def file(path)
    { "name" => path, "path" => path, "checksum" => checksum, "specificity" => "default" }
  end

  def names(cookbook, segment)
    cookbook[segment].map { |f| f["name"] }.sort
  end

  %w{0 1}.each do |api_version|
    it "keeps the path below the segment in v#{api_version} names for a cookbook uploaded with all_files" do
      body = {
        "name" => "#{name}-1.0.0",
        "cookbook_name" => name,
        "version" => "1.0.0",
        "metadata" => { "name" => name, "version" => "1.0.0" },
        "all_files" => [
          file("recipes/default.rb"),
          file("templates/default/conf/app.erb"),
          file("files/default/x.txt"),
          file("README.md"),
        ],
      }
      code, = request(:put, "/organizations/org/cookbooks/#{name}/1.0.0", body, "2")
      expect(code).to eq "201"

      code, cookbook = request(:get, "/organizations/org/cookbooks/#{name}/1.0.0", nil, api_version)
      expect(code).to eq "200"
      expect(names(cookbook, "recipes")).to eq ["default.rb"]
      expect(names(cookbook, "templates")).to eq ["default/conf/app.erb"]
      expect(names(cookbook, "files")).to eq ["default/x.txt"]
      expect(names(cookbook, "root_files")).to eq ["README.md"]
    end
  end

  it "returns the names a v1 client uploaded" do
    files = [file("templates/default/conf/app.erb").merge("name" => "default/conf/app.erb")]
    body = {
      "name" => "#{name}-1.0.0",
      "cookbook_name" => name,
      "version" => "1.0.0",
      "metadata" => { "name" => name, "version" => "1.0.0" },
      "templates" => files,
    }
    code, = request(:put, "/organizations/org/cookbooks/#{name}/1.0.0", body)
    expect(code).to eq "201"

    _, cookbook = request(:get, "/organizations/org/cookbooks/#{name}/1.0.0")
    expect(names(cookbook, "templates")).to eq ["default/conf/app.erb"]

    _, cookbook = request(:get, "/organizations/org/cookbooks/#{name}/1.0.0", nil, "2")
    expect(cookbook["all_files"].map { |f| f["name"] }).to eq ["templates/default/conf/app.erb"]
  end
end
