// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

extension CheckoutAPI {
  nonisolated struct CampaignQuery: GraphQLQuery {
    static let operationName: String = "Campaign"
    static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"query Campaign($id: ID!) { campaign(id: $id) { __typename id title goal raised } }"#
      ))

    public var id: ID

    public init(id: ID) {
      self.id = id
    }

    @_spi(Unsafe) public var __variables: Variables? { ["id": id] }

    nonisolated struct Data: CheckoutAPI.SelectionSet {
      let __data: DataDict
      init(_dataDict: DataDict) { __data = _dataDict }

      static var __parentType: any ApolloAPI.ParentType { CheckoutAPI.Objects.Query }
      static var __selections: [ApolloAPI.Selection] { [
        .field("campaign", Campaign?.self, arguments: ["id": .variable("id")]),
      ] }
      static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        CampaignQuery.Data.self
      ] }

      var campaign: Campaign? { __data["campaign"] }

      /// Campaign
      ///
      /// Parent Type: `Campaign`
      nonisolated struct Campaign: CheckoutAPI.SelectionSet {
        let __data: DataDict
        init(_dataDict: DataDict) { __data = _dataDict }

        static var __parentType: any ApolloAPI.ParentType { CheckoutAPI.Objects.Campaign }
        static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("id", CheckoutAPI.ID.self),
          .field("title", String.self),
          .field("goal", Int.self),
          .field("raised", Int.self),
        ] }
        static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          CampaignQuery.Data.Campaign.self
        ] }

        var id: CheckoutAPI.ID { __data["id"] }
        var title: String { __data["title"] }
        var goal: Int { __data["goal"] }
        var raised: Int { __data["raised"] }
      }
    }
  }

}