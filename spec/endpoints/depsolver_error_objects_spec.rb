require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

# The bodies here are the ones oc-chef-pedant's depsolver_spec.rb expects
# from the Chef Infra Server.
describe "POST /environments/ENV/cookbook_versions 412 bodies" do
  before :all do
    @server = ChefZero::Server.new(port: 8889.upto(9999), single_org: false)
    @server.start_background
    code, = request(:post, "/organizations", "name" => "org", "full_name" => "Org")
    expect(code).to eq "201"

    upload("foo", "1.2.3")
    upload("bar", "2.0.0")
    upload("needs_ghost", "1.0.0", "ghost" => ">= 0.0.0")
    upload("needs_new_bar", "1.0.0", "bar" => "> 2.0.0")
    env = { "name" => "no_foo", "cookbook_versions" => { "foo" => "> 5.0.0" } }
    code, = request(:post, "/organizations/org/environments", env)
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

  def solve(run_list, env = "_default")
    request(:post, "/organizations/org/environments/#{env}/cookbook_versions", "run_list" => run_list)
  end

  def expect_412(run_list, error, env = "_default")
    code, body = solve(run_list, env)
    expect(code).to eq "412"
    expect(body).to eq("error" => [error])
  end

  it "reports a cookbook that doesn't exist" do
    expect_412(["this_does_not_exist"], {
      "message" => "Run list contains invalid items: no such cookbook this_does_not_exist.",
      "non_existent_cookbooks" => ["this_does_not_exist"],
      "cookbooks_with_no_versions" => [],
    })
  end

  it "reports every cookbook that doesn't exist" do
    expect_412(%w{this_does_not_exist also_this_one}, {
      "message" => "Run list contains invalid items: no such cookbooks this_does_not_exist, also_this_one.",
      "non_existent_cookbooks" => %w{this_does_not_exist also_this_one},
      "cookbooks_with_no_versions" => [],
    })
  end

  it "reports only missing cookbooks when the run list also asks for a missing version" do
    expect_412(["this_does_not_exist", "foo@2.0.0"], {
      "message" => "Run list contains invalid items: no such cookbook this_does_not_exist.",
      "non_existent_cookbooks" => ["this_does_not_exist"],
      "cookbooks_with_no_versions" => [],
    })
  end

  it "reports a run list version that doesn't exist" do
    expect_412(["bar@2.0.0", "foo@3.0.0"], {
      "message" => "Run list contains invalid items: no versions match the constraints on cookbook (foo = 3.0.0).",
      "non_existent_cookbooks" => [],
      "cookbooks_with_no_versions" => ["(foo = 3.0.0)"],
    })
  end

  it "reports a cookbook the environment filters out" do
    expect_412(["foo"], {
      "message" => "Run list contains invalid items: no versions match the constraints on cookbook (foo >= 0.0.0).",
      "non_existent_cookbooks" => [],
      "cookbooks_with_no_versions" => ["(foo >= 0.0.0)"],
    }, "no_foo")
  end

  it "reports a dependency that doesn't exist" do
    code, body = solve(["needs_ghost"])
    expect(code).to eq "412"
    error = body["error"].first
    expect(error["message"]).to start_with("Unable to satisfy constraints on package ghost, which does not exist, due to solution constraint (needs_ghost >= 0.0.0).")
    expect(error["unsatisfiable_run_list_item"]).to eq "(needs_ghost >= 0.0.0)"
    expect(error["non_existent_cookbooks"]).to eq ["ghost"]
    expect(error["most_constrained_cookbooks"]).to be_a(Array)
  end

  it "reports a dependency with no new enough version" do
    code, body = solve(["needs_new_bar"])
    expect(code).to eq "412"
    error = body["error"].first
    expect(error["message"]).to start_with("Unable to satisfy constraints on package bar due to solution constraint (needs_new_bar >= 0.0.0).")
    expect(error["unsatisfiable_run_list_item"]).to eq "(needs_new_bar >= 0.0.0)"
    expect(error["non_existent_cookbooks"]).to eq []
  end

  it "blames the run list item that can't be added" do
    code, body = solve(["foo", "bar@2.0.0", "needs_new_bar"])
    expect(code).to eq "412"
    expect(body["error"].first["unsatisfiable_run_list_item"]).to eq "(needs_new_bar >= 0.0.0)"
  end
end
