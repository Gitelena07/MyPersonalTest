import { LightningElement, api, wire } from 'lwc';
import getEmailData from '@salesforce/apex/InvoicePDFController.getEmailData';
import sendEmail from '@salesforce/apex/InvoicePDFController.sendEmail';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { CloseActionScreenEvent } from 'lightning/actions';
import { NavigationMixin } from 'lightning/navigation';

export default class SendInvoice extends NavigationMixin(LightningElement) {
    @api recordId;
    
    emailTo = '';
    contactName = ''; 
    subject = '';
    body = '';
    fileId = '';      
    
    isLoading = true;

    @wire(getEmailData, { oppId: '$recordId' })
    wiredData({ error, data }) {
        if (data) {
            this.emailTo = data.email;
            this.contactName = data.name;
            this.subject = data.subject;
            this.body = data.body;
            this.fileId = data.fileId;
            this.isLoading = false;
        } else if (error) {
            this.handleError(error); 
            this.isLoading = false;
        }
    }

    handleBodyChange(event) { this.body = event.target.value; }

    openPreview() {
        if (!this.fileId) {
            this.showToast('Warning', 'Invoice PDF not found. Generate it first.', 'warning');
            return;
        }
        
        this[NavigationMixin.Navigate]({
            type: 'standard__namedPage',
            attributes: {
                pageName: 'filePreview'
            },
            state: {
                selectedRecordId: this.fileId 
            }
        });
    }

    handleSend() {
        this.isLoading = true;
        
        // Call Apex (without fileId)
        sendEmail({ 
            oppId: this.recordId, 
            emailTo: this.emailTo, 
            subject: this.subject, 
            body: this.body 
        })
        .then(() => {
            this.showToast('Success', 'Email sent successfully!', 'success');
            this.closeAction();
        })
        .catch(error => {
            // If Apex falls, we end up here
            this.handleError(error);
            this.isLoading = false;
        });
    }

    // --- safe error handling ---
    handleError(error) {
        console.error('Full Error Object:', JSON.parse(JSON.stringify(error))); // Error in the console F12
        
        let message = 'Unknown Error';
        
        // Checking different Salesforce error formats
        if (error) {
            if (error.body && error.body.message) {
                message = error.body.message;
            } else if (error.message) {
                message = error.message;
            } else if (Array.isArray(error.body) && error.body.length > 0) {
                message = error.body[0].message;
            }
        }

        this.showToast('Error', message, 'error');
    }

    closeAction() {
        this.dispatchEvent(new CloseActionScreenEvent());
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}