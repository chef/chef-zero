require "chef_zero/server"
require "json"
require "net/http" unless defined?(Net::HTTP)
require "uri" unless defined?(URI)

describe "deleting policies that a policy group uses" do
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

  let(:suffix) { rand(1 << 32).to_s(16) }
  let(:policy) { "policy-#{suffix}" }
  let(:group) { "group-#{suffix}" }
  let(:revision) { "1111111111111111111111111111111111111111" }
  let(:other_revision) { "2222222222222222222222222222222222222222" }

  def policy_body(name, revision_id)
    {
      "name" => name,
      "revision_id" => revision_id,
      "run_list" => ["recipe[x::default]"],
      "cookbook_locks" => {
        "x" => { "identifier" => "abc", "dotted_decimal_identifier" => "1.0.0", "version" => "1.0.0" },
      },
    }
  end

  before :each do
    code, = request(:put, "/organizations/org/policy_groups/#{group}/policies/#{policy}", policy_body(policy, revision))
    expect(code).to eq "201"
  end

  it "DELETE /policies/NAME removes the policy from every policy group" do
    code, = request(:delete, "/organizations/org/policies/#{policy}")
    expect(code).to eq "200"

    code, body = request(:get, "/organizations/org/policy_groups/#{group}")
    expect(code).to eq "200"
    expect(body["policies"]).to eq({})

    _, body = request(:get, "/organizations/org/policy_groups")
    expect(body[group]).not_to have_key("policies")

    code, = request(:get, "/organizations/org/policy_groups/#{group}/policies/#{policy}")
    expect(code).to eq "404"
  end

  it "DELETE /policies/NAME/revisions/REVISION removes the revision from every policy group that uses it" do
    other_group = "other-#{suffix}"
    code, = request(:post, "/organizations/org/policies/#{policy}/revisions", policy_body(policy, other_revision))
    expect(code).to eq "201"
    code, = request(:put, "/organizations/org/policy_groups/#{other_group}/policies/#{policy}", policy_body(policy, other_revision))
    expect(code).to eq "201"

    code, = request(:delete, "/organizations/org/policies/#{policy}/revisions/#{revision}")
    expect(code).to eq "200"

    _, body = request(:get, "/organizations/org/policy_groups/#{group}")
    expect(body["policies"]).to eq({})
    code, = request(:get, "/organizations/org/policy_groups/#{group}/policies/#{policy}")
    expect(code).to eq "404"

    # The group that uses a different revision keeps it.
    _, body = request(:get, "/organizations/org/policy_groups/#{other_group}")
    expect(body["policies"]).to eq(policy => { "revision_id" => other_revision })
  end
end
