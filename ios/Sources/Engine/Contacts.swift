import Contacts
import Foundation

struct ContactGroup: Identifiable, @unchecked Sendable {
    enum Reason { case phone, email, name }
    let contacts: [CNContact]   // most complete first
    let reason: Reason
    var id: String { contacts[0].identifier }
}

enum ContactScanner {
    static let keys: [CNKeyDescriptor] = [
        CNContactVCardSerialization.descriptorForRequiredKeys(),
        CNContactFormatter.descriptorForRequiredKeys(for: .fullName),
        CNContactPhoneNumbersKey, CNContactEmailAddressesKey, CNContactPostalAddressesKey, CNContactUrlAddressesKey,
        CNContactOrganizationNameKey, CNContactJobTitleKey, CNContactDepartmentNameKey, CNContactBirthdayKey,
        CNContactSocialProfilesKey, CNContactInstantMessageAddressesKey, CNContactDatesKey, CNContactRelationsKey,
        CNContactImageDataKey, CNContactImageDataAvailableKey, CNContactThumbnailImageDataKey,
    ].map { ($0 as? CNKeyDescriptor) ?? ($0 as! NSString) }

    static func name(_ c: CNContact) -> String {
        if let n = CNContactFormatter.string(from: c, style: .fullName), !n.isEmpty { return n }
        if !c.organizationName.isEmpty { return c.organizationName }
        return c.phoneNumbers.first?.value.stringValue ?? c.emailAddresses.first.map { $0.value as String } ?? L("Tanpa nama")
    }

    /// 0812…, +62 812… and 62812… are the same number.
    static func normalize(_ phone: String) -> String? {
        var d = phone.filter(\.isASCII).filter(\.isNumber)
        if phone.hasPrefix("+62") || (d.hasPrefix("62") && d.count >= 11) { d.removeFirst(2) }
        else if d.hasPrefix("0") { d.removeFirst() }
        return d.count >= 7 ? d : nil
    }

    static func scan() throws -> (total: Int, groups: [ContactGroup]) {
        var all: [CNContact] = []
        let req = CNContactFetchRequest(keysToFetch: keys)
        req.unifyResults = true
        try CNContactStore().enumerateContacts(with: req) { c, _ in all.append(c) }
        return (all.count, group(all))
    }

    /// A contact is only put in one group, by its strongest match: phone, then email, then full name.
    static func group(_ all: [CNContact]) -> [ContactGroup] {
        var used = Set<String>(), out: [ContactGroup] = []
        func collect(_ reason: ContactGroup.Reason, _ keysOf: (CNContact) -> [String]) {
            var buckets: [String: [CNContact]] = [:], order: [String] = []
            for c in all { for k in Set(keysOf(c)).sorted() { if buckets[k] == nil { order.append(k) }; buckets[k, default: []].append(c) } }
            for k in order {
                let free = buckets[k]!.filter { !used.contains($0.identifier) }
                guard free.count > 1 else { continue }
                used.formUnion(free.map(\.identifier))
                out.append(ContactGroup(contacts: free.sorted { richness($0) > richness($1) }, reason: reason))
            }
        }
        collect(.phone) { $0.phoneNumbers.compactMap { normalize($0.value.stringValue) } }
        collect(.email) { $0.emailAddresses.map { ($0.value as String).lowercased() } }
        collect(.name) { c in
            let n = [c.givenName, c.middleName, c.familyName].joined(separator: " ").split(separator: " ").joined(separator: " ").lowercased()
            return n.count > 2 ? [n] : []
        }
        return out
    }

    private static func richness(_ c: CNContact) -> Int {
        c.phoneNumbers.count + c.emailAddresses.count + c.postalAddresses.count + (c.imageDataAvailable ? 2 : 0)
            + (c.familyName.isEmpty ? 0 : 1) + (c.organizationName.isEmpty ? 0 : 1) + (c.birthday == nil ? 0 : 1)
    }

    // MARK: Merge

    static var backupFolder: URL {
        URL.documentsDirectory.appendingPathComponent("Kontak", isDirectory: true)
    }

    /// Writes the originals to a vCard first; without that backup nothing is changed.
    static func merge(_ g: ContactGroup) throws -> URL {
        try FileManager.default.createDirectory(at: backupFolder, withIntermediateDirectories: true)
        let stamp = Date().formatted(.iso8601.dateSeparator(.dash).timeSeparator(.omitted))
        let file = backupFolder.appendingPathComponent("kontak-\(stamp)-\(UUID().uuidString.prefix(4)).vcf")
        try CNContactVCardSerialization.data(with: g.contacts).write(to: file, options: .atomic)

        let main = combined(g.contacts)
        let save = CNSaveRequest()
        save.update(main)
        for c in g.contacts.dropFirst() { save.delete(c.mutableCopy() as! CNMutableContact) }
        try CNContactStore().execute(save)
        return file
    }

    static func combined(_ contacts: [CNContact]) -> CNMutableContact {
        let m = contacts[0].mutableCopy() as! CNMutableContact
        var phones = Set(m.phoneNumbers.map { normalize($0.value.stringValue) ?? $0.value.stringValue })
        var emails = Set(m.emailAddresses.map { ($0.value as String).lowercased() })
        for c in contacts.dropFirst() {
            for p in c.phoneNumbers where phones.insert(normalize(p.value.stringValue) ?? p.value.stringValue).inserted {
                m.phoneNumbers.append(CNLabeledValue(label: p.label, value: p.value))
            }
            for e in c.emailAddresses where emails.insert((e.value as String).lowercased()).inserted {
                m.emailAddresses.append(CNLabeledValue(label: e.label, value: e.value))
            }
            m.postalAddresses += fresh(c.postalAddresses, m.postalAddresses)
            m.urlAddresses += fresh(c.urlAddresses, m.urlAddresses)
            m.socialProfiles += fresh(c.socialProfiles, m.socialProfiles)
            m.instantMessageAddresses += fresh(c.instantMessageAddresses, m.instantMessageAddresses)
            m.dates += fresh(c.dates, m.dates)
            m.contactRelations += fresh(c.contactRelations, m.contactRelations)
            if m.givenName.isEmpty && m.familyName.isEmpty { m.givenName = c.givenName; m.middleName = c.middleName; m.familyName = c.familyName }
            if m.organizationName.isEmpty { m.organizationName = c.organizationName }
            if m.departmentName.isEmpty { m.departmentName = c.departmentName }
            if m.jobTitle.isEmpty { m.jobTitle = c.jobTitle }
            if m.birthday == nil { m.birthday = c.birthday }
            if !m.imageDataAvailable, let d = c.imageData { m.imageData = d }
        }
        return m
    }

    private static func fresh<V: NSObject>(_ add: [CNLabeledValue<V>], _ have: [CNLabeledValue<V>]) -> [CNLabeledValue<V>] {
        add.filter { a in !have.contains { $0.value.isEqual(a.value) } }.map { CNLabeledValue(label: $0.label, value: $0.value) }
    }
}
