@main
enum DiscussionSortDefaultsTests {
    static func main() {
        typealias Policy = DiscussionSortDefaults
        let reply = Policy.Option(id: "lastupdate_desc", title: "最新回复", subtitle: "")
        let latest = Policy.Option(id: Policy.latestPostID, title: "最新发布", subtitle: "")
        let hot = Policy.Option(id: "popular", title: "热门", subtitle: "")
        let serverLatest = Policy.Option(id: "other", title: "最新发布", subtitle: "")
        let subtitleLatest = Policy.Option(id: "dynamic", title: "发布时间", subtitle: Policy.latestPostID)
        precondition(Policy.preferredIndex([reply, latest, hot]) == 1)
        precondition(Policy.preferredIndex([hot, serverLatest, reply]) == 1)
        precondition(Policy.preferredIndex([reply, hot, subtitleLatest]) == 2)
        precondition(Policy.preferredIndex([reply, hot]) == 0)
        precondition(Policy.preferredIndex([]) == nil)
        print("5/5 discussion default sort checks passed")
    }
}
