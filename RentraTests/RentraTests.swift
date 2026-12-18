import Foundation
import SwiftData
import Testing
@testable import Rentra

private let calendar = Calendar.current

private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day))!
}

@MainActor
private func makeContext() throws -> ModelContext {
    let container = try ModelContainer(for: AppDatabase.schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    return ModelContext(container)
}

@MainActor
struct RentServiceTests {
    @Test func generatesOnePaymentPerMonthWithoutDuplicates() throws {
        let context = try makeContext()
        let property = Property(name: "Piso")
        context.insert(property)
        let tenant = Tenant(name: "Lucía", monthlyRent: 900, dueDay: 5, startDate: day(2026, 3, 15))
        context.insert(tenant)
        tenant.property = property

        RentService.generatePayments(in: context, through: day(2026, 6, 1))
        RentService.generatePayments(in: context, through: day(2026, 6, 20))

        let months = tenant.payments.map { calendar.component(.month, from: $0.month) }.sorted()
        #expect(months == [3, 4, 5, 6])
        #expect(tenant.payments.allSatisfy { $0.amountDue == 900 })
    }

    @Test func stopsAtTheEndOfTheContract() throws {
        let context = try makeContext()
        let tenant = Tenant(name: "Pablo", monthlyRent: 90, startDate: day(2026, 1, 1))
        tenant.endDate = day(2026, 2, 10)
        context.insert(tenant)

        RentService.generatePayments(in: context, through: day(2026, 6, 1))

        #expect(tenant.payments.count == 2)
    }

    @Test func rentChangeOnlyTouchesUnpaidPaymentsFromThisMonth() throws {
        let context = try makeContext()
        let tenant = Tenant(name: "Lucía", monthlyRent: 900, startDate: day(2026, 1, 1))
        context.insert(tenant)
        RentService.generatePayments(in: context, through: day(2026, 4, 1))
        tenant.payment(forMonth: day(2026, 4, 1))?.markPaid()

        tenant.monthlyRent = 950
        RentService.applyRentChange(to: tenant, from: day(2026, 3, 10))

        #expect(tenant.payment(forMonth: day(2026, 2, 1))?.amountDue == 900)
        #expect(tenant.payment(forMonth: day(2026, 3, 1))?.amountDue == 950)
        #expect(tenant.payment(forMonth: day(2026, 4, 1))?.amountDue == 900)
    }
}

struct PaymentStatusTests {
    @Test func statusDependsOnDueDayAndAmountPaid() {
        let tenant = Tenant(name: "Lucía", monthlyRent: 900, dueDay: 5)
        let payment = RentPayment(month: day(2026, 12, 1), amountDue: 900, tenant: tenant)

        #expect(payment.status(on: day(2026, 12, 5)) == .pending)
        #expect(payment.status(on: day(2026, 12, 6)) == .late)

        payment.amountPaid = 400
        #expect(payment.status(on: day(2026, 12, 3)) == .partial)
        #expect(payment.remaining == 500)

        payment.markPaid(on: day(2026, 12, 7))
        #expect(payment.status(on: day(2026, 12, 20)) == .paid)
    }

    @Test func totalsDoNotCountOverpayments() {
        let first = RentPayment(month: day(2026, 12, 1), amountDue: 900)
        first.amountPaid = 1_000
        let second = RentPayment(month: day(2026, 12, 1), amountDue: 100)
        let totals = CollectionTotals([first, second])
        #expect(totals.expected == 1_000)
        #expect(totals.collected == 900)
        #expect(totals.outstanding == 100)
    }
}

@MainActor
struct TaxSummaryTests {
    @Test func capsInterestAndRepairsByIncome() throws {
        let context = try makeContext()
        let property = Property(name: "Piso")
        context.insert(property)
        let tenant = Tenant(name: "Lucía", monthlyRent: 500, startDate: day(2026, 11, 1))
        context.insert(tenant)
        tenant.property = property
        RentService.generatePayments(in: context, through: day(2026, 12, 1))
        tenant.payment(forMonth: day(2026, 11, 1))?.markPaid()

        for (amount, category) in [(Decimal(800), ExpenseCategory.repairs), (400, .mortgageInterest), (300, .taxes), (2_000, .improvement)] {
            let expense = Expense(date: day(2026, 6, 1), amount: amount, category: category)
            context.insert(expense)
            expense.property = property
        }
        let old = Expense(date: day(2025, 6, 1), amount: 99, category: .taxes)
        context.insert(old)
        old.property = property

        let summary = TaxSummary(property: property, year: 2026)
        #expect(summary.income == 1_000)
        #expect(summary.collected == 500)
        #expect(summary.cappedSpent == 1_200)
        #expect(summary.cappedDeductible == 1_000)
        #expect(summary.cappedExcess == 200)
        #expect(summary.deductible == 1_300)
        #expect(summary.improvements == 2_000)
        #expect(summary.net == -300)
        #expect(summary.missingReceipts == 4)
    }

    @Test func splitsByOwnership() throws {
        let context = try makeContext()
        let property = Property(name: "Garaje", ownershipPercent: 50)
        context.insert(property)
        let tenant = Tenant(name: "Pablo", monthlyRent: 100, startDate: day(2026, 1, 1))
        context.insert(tenant)
        tenant.property = property
        RentService.generatePayments(in: context, through: day(2026, 12, 1))
        let expense = Expense(date: day(2026, 3, 1), amount: 60, category: .community)
        context.insert(expense)
        expense.property = property

        let summary = TaxSummary(property: property, year: 2026)
        #expect(summary.income == 600)
        #expect(summary.deductible == 30)
        #expect(summary.net == 570)
    }
}

@MainActor
struct RecurringExpenseTests {
    @Test func createsEachQuarterOnceAndRespectsDeletions() throws {
        let context = try makeContext()
        let property = Property(name: "Piso")
        context.insert(property)
        let template = RecurringExpense(amount: 255, category: .community, concept: "Escalera", frequency: .quarterly, startDate: day(2026, 1, 10))
        context.insert(template)
        template.property = property

        RecurringService.generate(in: context, through: day(2026, 8, 1))
        RecurringService.generate(in: context, through: day(2026, 8, 2))
        #expect(property.expenses.map { calendar.component(.month, from: $0.date) }.sorted() == [1, 4, 7])
        #expect(property.expenses.allSatisfy { $0.recurring === template && $0.amount == 255 && $0.nature == .fixed })

        // Lo que se borra a mano no vuelve; lo siguiente llega con el importe nuevo.
        if let april = property.expenses.first(where: { calendar.component(.month, from: $0.date) == 4 }) {
            context.delete(april)
        }
        try context.save()
        template.amount = 270
        RecurringService.generate(in: context, through: day(2026, 12, 31))
        let amounts = property.expenses.sorted { $0.date < $1.date }.map(\.amount)
        #expect(amounts == [255, 255, 270])
        #expect(template.annualAmount == 1_080)
    }

    @Test func stopsAtTheEndDate() throws {
        let context = try makeContext()
        let template = RecurringExpense(amount: 40, category: .supplies, frequency: .monthly, startDate: day(2026, 1, 5))
        template.endDate = day(2026, 3, 5)
        context.insert(template)

        RecurringService.generate(in: context, through: day(2026, 12, 1))

        #expect(template.occurrences.count == 3)
        #expect(template.nextDate() == nil)
        #expect(!template.isActive(on: day(2026, 4, 1)))
    }
}

@MainActor
struct ProfitAndLossTests {
    @Test func separatesFixedVariableFinancialAndInvestment() throws {
        let context = try makeContext()
        let property = Property(name: "Piso", ownershipPercent: 50)
        context.insert(property)
        let tenant = Tenant(name: "Lucía", monthlyRent: 1_000, startDate: day(2026, 1, 1))
        context.insert(tenant)
        tenant.property = property
        RentService.generatePayments(in: context, through: day(2026, 12, 1))

        let items: [(Decimal, ExpenseCategory, ExpenseNature?)] = [
            (1_000, .community, nil), (400, .insurance, nil), (600, .repairs, nil),
            (200, .supplies, .variable), (1_200, .mortgageInterest, nil), (3_000, .improvement, nil),
        ]
        for (amount, category, nature) in items {
            let expense = Expense(date: day(2026, 5, 1), amount: amount, category: category)
            context.insert(expense)
            expense.property = property
            if let nature { expense.nature = nature }
        }

        let pnl = ProfitAndLoss(property: property, year: 2026)
        #expect(pnl.income == 6_000)
        #expect(pnl.fixedTotal == 700)
        #expect(pnl.variableTotal == 400)
        #expect(pnl.operatingResult == 4_900)
        #expect(pnl.financial == 600)
        #expect(pnl.netResult == 4_300)
        #expect(pnl.investment == 1_500)
        #expect(pnl.afterInvestment == 2_800)
    }
}

struct ReminderTests {
    @Test func remindsOnDueDayAndAfterGraceUnlessPaid() {
        let tenant = Tenant(name: "Lucía", monthlyRent: 900, dueDay: 5, startDate: day(2026, 1, 1))
        let paid = RentPayment(month: day(2027, 1, 1), amountDue: 900, tenant: tenant)
        paid.markPaid()
        tenant.payments = [paid]

        let reminders = RentNotifier.reminders(for: [tenant], now: day(2026, 12, 6), graceDays: 3, hour: 10)
        let dates = reminders.map { calendar.dateComponents([.month, .day], from: $0.date) }

        // Diciembre: ya pasó el día 5, queda el aviso de retraso del 8. Enero está pagado. Febrero, los dos.
        #expect(dates.map(\.month) == [12, 2, 2])
        #expect(dates.map(\.day) == [8, 5, 8])
        #expect(reminders.first?.title == "Lucía no ha pagado diciembre")
    }
}

struct FormatTests {
    @Test func parsesSpanishAmounts() {
        #expect(Format.amount(from: "1.150") == 1_150)
        #expect(Format.amount(from: "1150,50") == Decimal(string: "1150.50"))
        #expect(Format.amount(from: "85.5") == Decimal(string: "85.5"))
        #expect(Format.amount(from: "") == nil)
    }
}

@MainActor
struct SampleDataTests {
    @Test func insertsOnceAndRemovesOnlySamples() throws {
        let context = try makeContext()
        let mine = Property(name: "Mi piso")
        context.insert(mine)
        let tenant = Tenant(name: "Ana", monthlyRent: 700, startDate: day(2026, 1, 1))
        context.insert(tenant)
        tenant.property = mine

        SampleData.insert(into: context, now: day(2026, 12, 16))
        SampleData.insert(into: context, now: day(2026, 12, 16))
        #expect(try context.fetchCount(FetchDescriptor<Property>()) == 4)
        #expect(try context.fetch(FetchDescriptor<RentPayment>()).contains { $0.status(on: day(2026, 12, 16)) == .late })
        #expect(try context.fetch(FetchDescriptor<Expense>()).contains { $0.receipt != nil })

        SampleData.remove(from: context)
        #expect(try context.fetch(FetchDescriptor<Property>()).map(\.name) == ["Mi piso"])
        #expect(try context.fetch(FetchDescriptor<Tenant>()).map(\.name) == ["Ana"])
        #expect(try context.fetchCount(FetchDescriptor<Expense>()) == 0)
        #expect(try context.fetch(FetchDescriptor<RentPayment>()).allSatisfy { $0.tenant?.name == "Ana" })
    }
}

@MainActor
struct AmortizationTests {
    private func rentedProperty(_ context: ModelContext, ownership: Decimal = 100, from start: Date) -> Property {
        let property = Property(name: "Piso", ownershipPercent: ownership)
        context.insert(property)
        let tenant = Tenant(name: "Lucía", monthlyRent: 1_000, startDate: start)
        context.insert(tenant)
        tenant.property = property
        RentService.generatePayments(in: context, through: day(2026, 12, 1))
        return property
    }

    @Test func baseIsTheGreaterOfCostShareAndCadastralConstruction() {
        let byCost = Property(name: "A")
        byCost.acquisitionCost = 100_000
        byCost.cadastralValue = 50_000
        byCost.cadastralConstructionValue = 20_000
        #expect(TaxSummary.amortizationBase(of: byCost) == 40_000)

        let byCadastre = Property(name: "B")
        byCadastre.acquisitionCost = 30_000
        byCadastre.cadastralValue = 100_000
        byCadastre.cadastralConstructionValue = 60_000
        #expect(TaxSummary.amortizationBase(of: byCadastre) == 60_000)

        let incomplete = Property(name: "C")
        incomplete.acquisitionCost = 100_000
        #expect(TaxSummary.amortizationBase(of: incomplete) == nil)
    }

    @Test func prorratesByRentedMonthsAndOwnership() throws {
        let context = try makeContext()
        let property = rentedProperty(context, ownership: 50, from: day(2026, 7, 1))
        property.acquisitionCost = 100_000
        property.cadastralValue = 50_000
        property.cadastralConstructionValue = 20_000

        // Base 40.000 · 3 % = 1200 al año; 6 meses alquilado → 600; la mitad es tuya → 300.
        let summary = TaxSummary(property: property, year: 2026)
        #expect(summary.hasAcquisitionData)
        #expect(summary.buildingAmortization == 300)
        #expect(summary.income == 3_000)
        #expect(summary.net == 2_700)

        // Comprado en septiembre: solo cuentan de septiembre a diciembre → 1200 · 4/12 · 50 % = 200.
        property.acquisitionDate = day(2026, 9, 15)
        #expect(TaxSummary(property: property, year: 2026).buildingAmortization == 200)
    }

    @Test func amortizesLastYearsImprovementsButNotThisYears() throws {
        let context = try makeContext()
        let property = rentedProperty(context, from: day(2025, 1, 1))
        for (date, amount) in [(day(2025, 4, 1), Decimal(10_000)), (day(2026, 4, 1), 5_000)] {
            let expense = Expense(date: date, amount: amount, category: .improvement)
            context.insert(expense)
            expense.property = property
        }

        let summary = TaxSummary(property: property, year: 2026)
        #expect(!summary.hasAcquisitionData)
        #expect(summary.buildingAmortization == 0)
        #expect(summary.improvementAmortization == 300)
        #expect(summary.improvements == 5_000)
        #expect(summary.net == 11_700)
        // La PyG no cambia: la amortización no sale de caja.
        #expect(ProfitAndLoss(properties: [property], year: 2026).investment == 5_000)
    }
}
