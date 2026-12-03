// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

extension CheckoutAPI {
  nonisolated struct DonateMutation: GraphQLMutation {
    static let operationName: String = "Donate"
    static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"mutation Donate($campaignId: ID!, $amount: Int!) { donate(campaignId: $campaignId, amount: $amount) { __typename id status amount } }"#
      ))

    public var campaignId: ID
    public var amount: Int32

    public init(
      campaignId: ID,
      amount: Int32
    ) {
      self.campaignId = campaignId
      self.amount = amount
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "campaignId": campaignId,
      "amount": amount
    ] }

    nonisolated struct Data: CheckoutAPI.SelectionSet {
      let __data: DataDict
      init(_dataDict: DataDict) { __data = _dataDict }

      static var __parentType: any ApolloAPI.ParentType { CheckoutAPI.Objects.Mutation }
      static var __selections: [ApolloAPI.Selection] { [
        .field("donate", Donate?.self, arguments: [
          "campaignId": .variable("campaignId"),
          "amount": .variable("amount")
        ]),
      ] }
      static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        DonateMutation.Data.self
      ] }

      var donate: Donate? { __data["donate"] }

      /// Donate
      ///
      /// Parent Type: `Donation`
      nonisolated struct Donate: CheckoutAPI.SelectionSet {
        let __data: DataDict
        init(_dataDict: DataDict) { __data = _dataDict }

        static var __parentType: any ApolloAPI.ParentType { CheckoutAPI.Objects.Donation }
        static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("id", CheckoutAPI.ID.self),
          .field("status", String.self),
          .field("amount", Int.self),
        ] }
        static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          DonateMutation.Data.Donate.self
        ] }

        var id: CheckoutAPI.ID { __data["id"] }
        var status: String { __data["status"] }
        var amount: Int { __data["amount"] }
      }
    }
  }

}